
A blockchain-based system that allows patients to grant temporary access to their medical records through NFT-based access passes. Healthcare providers receive time-limited credentials to view patient information while maintaining full patient control and audit trails.

## Overview

This smart contract manages medical record access through a token-based permission system. Patients mint access passes for specific doctors, set expiration times, and can revoke access at any time. The system tracks all access events and maintains complete transparency about who has viewed medical records.

## Core Features

### Access Pass Management
- Patients issue unique NFT passes to healthcare providers
- Each pass contains doctor information, access level, and expiration timestamp
- Passes can be revoked before expiration
- Automatic expiration handling prevents stale access

### Patient Record Control
- Patients register their records in the system
- Full ownership and control over who accesses data
- Emergency access override capability
- Transfer records to new wallet addresses

### Audit Trail
- Complete logging of all access grant and revocation events
- Track when doctors view records
- Maintain historical access patterns
- Query access history by patient or doctor

### Access Verification
- Real-time validation of access permissions
- Check active passes for specific doctors
- List all current access holders
- View detailed pass information

## Data Structures

**Access Pass NFT**
- Pass ID (unique identifier)
- Patient principal (record owner)
- Doctor principal (authorized viewer)
- Access level (standard, full, emergency)
- Issue date
- Expiration date
- Active status

**Patient Record**
- Patient principal
- Record hash (IPFS or encrypted storage reference)
- Registration timestamp
- Emergency access flag
- Active pass count

## Access Levels

- **Standard**: Basic medical information viewing
- **Full**: Complete record access including sensitive data
- **Emergency**: Override access for critical situations

## Security Features

- Only record owners can issue passes
- Automatic expiration enforcement
- Revocation capability
- Access level restrictions
- Audit trail immutability

## Usage Workflow

1. Patient registers medical record hash
2. Patient issues access pass to doctor with expiration time
3. Doctor verifies active access before viewing records
4. System logs access events
5. Access expires automatically or patient revokes manually
6. Complete audit trail maintained on-chain

## Technical Details

- Built with Clarity smart contract language
- NFT-based access token implementation
- Time-based expiration logic
- Event emission for transparency
- Error handling for all operations

## Contract Functions

### Patient Operations
- `register-patient-record`: Store encrypted record reference
- `issue-access-pass`: Grant doctor access with expiration
- `revoke-access-pass`: Remove doctor access immediately
- `enable-emergency-access`: Allow override access
- `transfer-record-ownership`: Change record controller

### Doctor Operations
- `verify-access`: Check if access is currently valid
- `get-access-details`: View pass information
- `log-record-access`: Record when viewing patient data

### Query Operations
- `get-patient-record`: Retrieve patient information
- `get-active-passes-for-patient`: List all current access holders
- `get-doctor-access-list`: Show all patients doctor can access
- `check-pass-expiration`: Verify if pass is still valid

## Installation

```bash
clarinet new hospital-records-access
cd hospital-records-access
clarinet contract new medical-records-access
clarinet check
```

## Testing

Run contract validation:
```bash
clarinet check
```

## Configuration

Edit `Clarinet.toml` to configure deployment settings and network parameters.

## License

MIT License - Built for healthcare privacy and patient data sovereignty
