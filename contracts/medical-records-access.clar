;; Hospital Medical Records Access Pass Smart Contract
;; Manages temporary access to patient medical records through NFT-based passes

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-expired (err u104))
(define-constant err-invalid-expiration (err u105))
(define-constant err-not-active (err u106))
(define-constant err-invalid-access-level (err u107))
(define-constant err-no-emergency-access (err u108))
(define-constant err-record-not-registered (err u109))
(define-constant err-pass-limit-reached (err u110))

;; Access level constants
(define-constant access-level-standard u1)
(define-constant access-level-full u2)
(define-constant access-level-emergency u3)

;; Data Variables
(define-data-var next-pass-id uint u1)
(define-data-var total-records-registered uint u0)
(define-data-var total-passes-issued uint u0)
(define-data-var total-access-events uint u0)

;; Data Maps

;; Patient medical records registry
(define-map patient-records
  principal
  {
    record-hash: (string-ascii 256),
    registration-time: uint,
    emergency-access-enabled: bool,
    active-pass-count: uint,
    last-modified: uint
  }
)

;; Access pass NFT storage
(define-map access-passes
  uint
  {
    patient: principal,
    doctor: principal,
    access-level: uint,
    issue-time: uint,
    expiration-time: uint,
    is-active: bool,
    revocation-time: (optional uint)
  }
)

;; Index: patient -> list of pass IDs
(define-map patient-pass-ids
  principal
  (list 100 uint)
)

;; Index: doctor -> list of pass IDs
(define-map doctor-pass-ids
  principal
  (list 100 uint)
)

;; Specific patient-doctor pass lookup
(define-map patient-doctor-pass
  { patient: principal, doctor: principal }
  uint
)

;; Access event log
(define-map access-events
  uint
  {
    pass-id: uint,
    doctor: principal,
    patient: principal,
    access-time: uint,
    access-type: (string-ascii 32)
  }
)

;; Emergency access registry
(define-map emergency-access-log
  { patient: principal, doctor: principal }
  {
    access-time: uint,
    reason: (string-ascii 256)
  }
)

;; Read-only functions

;; Get patient record information
(define-read-only (get-patient-record (patient principal))
  (map-get? patient-records patient)
)

;; Get access pass details
(define-read-only (get-access-pass (pass-id uint))
  (map-get? access-passes pass-id)
)

;; Check if access is currently valid
(define-read-only (verify-access (patient principal) (doctor principal))
  (let
    (
      (pass-id-opt (map-get? patient-doctor-pass { patient: patient, doctor: doctor }))
    )
    (match pass-id-opt
      pass-id
      (match (map-get? access-passes pass-id)
        pass-data
        (ok {
          is-valid: (and 
            (get is-active pass-data)
            (<= burn-block-height (get expiration-time pass-data))
          ),
          pass-id: pass-id,
          access-level: (get access-level pass-data),
          expires-at: (get expiration-time pass-data)
        })
        (err err-not-found)
      )
      (err err-not-found)
    )
  )
)

;; Check if a specific pass has expired
(define-read-only (check-pass-expiration (pass-id uint))
  (match (map-get? access-passes pass-id)
    pass-data
    (ok (> burn-block-height (get expiration-time pass-data)))
    (err err-not-found)
  )
)

;; Get all active passes for a patient
(define-read-only (get-active-passes-for-patient (patient principal))
  (default-to (list) (map-get? patient-pass-ids patient))
)

;; Get all passes where doctor has access
(define-read-only (get-doctor-access-list (doctor principal))
  (default-to (list) (map-get? doctor-pass-ids doctor))
)

;; Get total number of registered records
(define-read-only (get-total-records)
  (ok (var-get total-records-registered))
)

;; Get total passes issued
(define-read-only (get-total-passes)
  (ok (var-get total-passes-issued))
)

;; Get access event details
(define-read-only (get-access-event (event-id uint))
  (map-get? access-events event-id)
)

;; Get emergency access log
(define-read-only (get-emergency-access (patient principal) (doctor principal))
  (map-get? emergency-access-log { patient: patient, doctor: doctor })
)

;; Check if patient has registered record
(define-read-only (is-patient-registered (patient principal))
  (ok (is-some (map-get? patient-records patient)))
)

;; Get next pass ID
(define-read-only (get-next-pass-id)
  (ok (var-get next-pass-id))
)

;; Public functions

;; Register patient medical record
(define-public (register-patient-record (record-hash (string-ascii 256)))
  (let
    (
      (patient tx-sender)
    )
    (asserts! (is-none (map-get? patient-records patient)) err-already-exists)
    (map-set patient-records patient {
      record-hash: record-hash,
      registration-time: burn-block-height,
      emergency-access-enabled: false,
      active-pass-count: u0,
      last-modified: burn-block-height
    })
    (var-set total-records-registered (+ (var-get total-records-registered) u1))
    (ok true)
  )
)

;; Update patient record hash
(define-public (update-patient-record (record-hash (string-ascii 256)))
  (let
    (
      (patient tx-sender)
      (existing-record (unwrap! (map-get? patient-records patient) err-record-not-registered))
    )
    (map-set patient-records patient (merge existing-record {
      record-hash: record-hash,
      last-modified: burn-block-height
    }))
    (ok true)
  )
)

;; Issue access pass to a doctor
(define-public (issue-access-pass (doctor principal) (access-level uint) (expiration-blocks uint))
  (let
    (
      (patient tx-sender)
      (pass-id (var-get next-pass-id))
      (expiration-time (+ burn-block-height expiration-blocks))
      (patient-record (unwrap! (map-get? patient-records patient) err-record-not-registered))
      (existing-pass (map-get? patient-doctor-pass { patient: patient, doctor: doctor }))
    )
    ;; Validate inputs
    (asserts! (> expiration-blocks u0) err-invalid-expiration)
    (asserts! (or 
      (is-eq access-level access-level-standard)
      (is-eq access-level access-level-full)
      (is-eq access-level access-level-emergency)
    ) err-invalid-access-level)
    
    ;; Check if pass already exists for this patient-doctor pair
    (asserts! (is-none existing-pass) err-already-exists)
    
    ;; Check pass limit
    (asserts! (< (get active-pass-count patient-record) u100) err-pass-limit-reached)
    
    ;; Create new pass
    (map-set access-passes pass-id {
      patient: patient,
      doctor: doctor,
      access-level: access-level,
      issue-time: burn-block-height,
      expiration-time: expiration-time,
      is-active: true,
      revocation-time: none
    })
    
    ;; Update indices
    (map-set patient-doctor-pass { patient: patient, doctor: doctor } pass-id)
    
    ;; Update patient pass list
    (let
      (
        (current-patient-passes (default-to (list) (map-get? patient-pass-ids patient)))
      )
      (map-set patient-pass-ids patient (unwrap-panic (as-max-len? (append current-patient-passes pass-id) u100)))
    )
    
    ;; Update doctor pass list
    (let
      (
        (current-doctor-passes (default-to (list) (map-get? doctor-pass-ids doctor)))
      )
      (map-set doctor-pass-ids doctor (unwrap-panic (as-max-len? (append current-doctor-passes pass-id) u100)))
    )
    
    ;; Update counters
    (map-set patient-records patient (merge patient-record {
      active-pass-count: (+ (get active-pass-count patient-record) u1)
    }))
    (var-set next-pass-id (+ pass-id u1))
    (var-set total-passes-issued (+ (var-get total-passes-issued) u1))
    
    (ok pass-id)
  )
)

;; Revoke access pass
(define-public (revoke-access-pass (doctor principal))
  (let
    (
      (patient tx-sender)
      (pass-id (unwrap! (map-get? patient-doctor-pass { patient: patient, doctor: doctor }) err-not-found))
      (pass-data (unwrap! (map-get? access-passes pass-id) err-not-found))
      (patient-record (unwrap! (map-get? patient-records patient) err-record-not-registered))
    )
    ;; Verify ownership
    (asserts! (is-eq (get patient pass-data) patient) err-unauthorized)
    (asserts! (get is-active pass-data) err-not-active)
    
    ;; Revoke pass
    (map-set access-passes pass-id (merge pass-data {
      is-active: false,
      revocation-time: (some burn-block-height)
    }))
    
    ;; Update patient record
    (map-set patient-records patient (merge patient-record {
      active-pass-count: (- (get active-pass-count patient-record) u1)
    }))
    
    ;; Remove from lookup
    (map-delete patient-doctor-pass { patient: patient, doctor: doctor })
    
    (ok true)
  )
)

;; Enable emergency access for patient records
(define-public (enable-emergency-access)
  (let
    (
      (patient tx-sender)
      (patient-record (unwrap! (map-get? patient-records patient) err-record-not-registered))
    )
    (map-set patient-records patient (merge patient-record {
      emergency-access-enabled: true,
      last-modified: burn-block-height
    }))
    (ok true)
  )
)

;; Disable emergency access
(define-public (disable-emergency-access)
  (let
    (
      (patient tx-sender)
      (patient-record (unwrap! (map-get? patient-records patient) err-record-not-registered))
    )
    (map-set patient-records patient (merge patient-record {
      emergency-access-enabled: false,
      last-modified: burn-block-height
    }))
    (ok true)
  )
)

;; Log access event when doctor accesses records
(define-public (log-record-access (patient principal))
  (let
    (
      (doctor tx-sender)
      (event-id (var-get total-access-events))
      (pass-id-opt (map-get? patient-doctor-pass { patient: patient, doctor: doctor }))
    )
    (match pass-id-opt
      pass-id
      (let
        (
          (pass-data (unwrap! (map-get? access-passes pass-id) err-not-found))
        )
        ;; Verify access is valid
        (asserts! (get is-active pass-data) err-not-active)
        (asserts! (<= burn-block-height (get expiration-time pass-data)) err-expired)
        
        ;; Log the access
        (map-set access-events event-id {
          pass-id: pass-id,
          doctor: doctor,
          patient: patient,
          access-time: burn-block-height,
          access-type: "standard"
        })
        
        (var-set total-access-events (+ event-id u1))
        (ok event-id)
      )
      err-unauthorized
    )
  )
)

;; Log emergency access
(define-public (log-emergency-access (patient principal) (reason (string-ascii 256)))
  (let
    (
      (doctor tx-sender)
      (patient-record (unwrap! (map-get? patient-records patient) err-record-not-registered))
      (event-id (var-get total-access-events))
    )
    ;; Check if emergency access is enabled
    (asserts! (get emergency-access-enabled patient-record) err-no-emergency-access)
    
    ;; Log emergency access
    (map-set emergency-access-log { patient: patient, doctor: doctor } {
      access-time: burn-block-height,
      reason: reason
    })
    
    ;; Log as access event
    (map-set access-events event-id {
      pass-id: u0,
      doctor: doctor,
      patient: patient,
      access-time: burn-block-height,
      access-type: "emergency"
    })
    
    (var-set total-access-events (+ event-id u1))
    (ok event-id)
  )
)

;; Transfer record ownership to new principal
(define-public (transfer-record-ownership (new-owner principal))
  (let
    (
      (current-owner tx-sender)
      (record-data (unwrap! (map-get? patient-records current-owner) err-record-not-registered))
      (pass-ids (default-to (list) (map-get? patient-pass-ids current-owner)))
    )
    ;; Verify new owner doesn't have existing record
    (asserts! (is-none (map-get? patient-records new-owner)) err-already-exists)
    
    ;; Transfer record
    (map-set patient-records new-owner record-data)
    (map-delete patient-records current-owner)
    
    ;; Transfer pass IDs
    (map-set patient-pass-ids new-owner pass-ids)
    (map-delete patient-pass-ids current-owner)
    
    (ok true)
  )
)

;; Extend pass expiration
(define-public (extend-pass-expiration (doctor principal) (additional-blocks uint))
  (let
    (
      (patient tx-sender)
      (pass-id (unwrap! (map-get? patient-doctor-pass { patient: patient, doctor: doctor }) err-not-found))
      (pass-data (unwrap! (map-get? access-passes pass-id) err-not-found))
    )
    ;; Verify ownership and validity
    (asserts! (is-eq (get patient pass-data) patient) err-unauthorized)
    (asserts! (get is-active pass-data) err-not-active)
    (asserts! (> additional-blocks u0) err-invalid-expiration)
    
    ;; Extend expiration
    (map-set access-passes pass-id (merge pass-data {
      expiration-time: (+ (get expiration-time pass-data) additional-blocks)
    }))
    
    (ok true)
  )
)

;; title: medical-records-access
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

