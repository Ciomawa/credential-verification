# Academic Credential Verification System - Educational Achievement Registry

A blockchain-based smart contract for verifying and managing academic credentials with employer verification requests and secure escrow.

## Features

- **Credential Issuance**: Holders can register verified academic credentials
- **Credential Verification**: Employers can verify credentials at listed values
- **Request System**: Employers can submit time-limited verification requests
- **Holder History**: Track verified credentials, value, and active credentials
- **Verification Fees**: Configurable platform fees (0-10%)
- **Escrow Protection**: Secure fund handling for all transactions

## Contract Functions

### Public Functions

- `issue-academic-credential`: Register verified academic credential
- `verify-credential-value`: Verify credential at listed value
- `submit-employer-request`: Place time-limited verification request
- `accept-employer-request`: Accept employer's verification request
- `revoke-credential`: Remove credential from verification
- `reclaim-expired-employer-request`: Retrieve expired request funds
- `update-verification-fee`: Admin fee adjustment

### Read-Only Functions

- `get-academic-credential`: Retrieve credential details
- `get-employer-request`: Check request information
- `get-holder-verification-history`: View holder statistics
- `get-verification-fee`: Current fee percentage
- `get-system-volume`: Total transaction volume
- `calculate-verification-fee`: Preview fee split

## Security Features

- Comprehensive input validation
- Ownership verification
- Self-transfer prevention
- Escrow-based fund protection
- Expiration-based request management
- Admin-only configuration

## Error Codes

- `6001`: Invalid access
- `6002`: Credential missing
- `6003`: Duplicate credential
- `6004`: Insufficient balance
- `6005`: Invalid value
- `6006`: Self-transfer blocked
- `6007`: Holder mismatch
- `6008`: Invalid data
- `6009`: Verification expired
- `6010`: Verification inactive
