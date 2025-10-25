# JuryChain

A decentralized jury system for transparent case verdicts with cryptographic proof on the Stacks blockchain.

## Overview

JuryChain is a Clarity smart contract that implements a jury assembly protocol with cryptographic verdict transparency. The system enables decentralized dispute resolution through a commit-reveal voting scheme, ensuring juror privacy during deliberation while maintaining complete transparency of final verdicts on-chain.

## Features

- **Decentralized Case Management**: Anyone can create a case by specifying a defendant and case description
- **Permissionless Jury Registration**: Any eligible party (excluding plaintiff and defendant) can register as a juror for open cases
- **Commit-Reveal Voting**: Cryptographic commit-reveal scheme prevents vote manipulation and ensures juror independence
- **Transparent Verdicts**: All votes and verdicts are permanently recorded on the blockchain after revelation
- **Configurable Quorum**: Minimum juror threshold can be adjusted by contract owner
- **Juror History Tracking**: Comprehensive tracking of juror participation across multiple cases
- **Access Control**: Built-in authorization checks prevent conflicts of interest

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Contract Version**: 1.0.0
- **Default Minimum Jurors**: 3
- **Maximum Case Description Length**: 500 ASCII characters
- **Vote Hash Algorithm**: SHA-256

## Architecture

### Data Structures

**Cases Map**
- Stores case metadata including plaintiff, defendant, description, status, timestamps, and vote tallies
- Tracks verdict once case is finalized
- Status values: "open" or "closed"

**Jurors Map**
- Maps case ID and juror principal to juror participation data
- Stores committed vote hash, revealed vote, and revelation status
- Records registration timestamp

**Juror Registry**
- Global registry tracking each juror's total case participation
- Maintains active status flag

### Voting Process

The contract implements a two-phase commit-reveal voting scheme:

1. **Commit Phase**: Jurors submit a SHA-256 hash of their vote combined with a random salt and their principal address
2. **Reveal Phase**: Jurors reveal their actual vote and salt, which is verified against the committed hash

This mechanism prevents:
- Vote manipulation based on early results
- Juror coercion or influence
- Front-running attacks

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity smart contract development tool
- Node.js (v14 or higher)
- Git

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd JuryChain
```

2. Install dependencies:
```bash
cd JuryChain_contract
npm install
```

3. Verify installation:
```bash
clarinet --version
```

## Usage Examples

### Creating a Case

```clarity
(contract-call? .JuryChain create-case
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
    "Contract dispute regarding payment terms")
```

### Registering as a Juror

```clarity
(contract-call? .JuryChain register-as-juror u1)
```

### Committing a Vote

Generate a vote hash off-chain using SHA-256:
```
hash = SHA256(vote_byte + salt + juror_principal)
```

Then commit:
```clarity
(contract-call? .JuryChain commit-vote
    u1
    0x1a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8d9e0f1a2b)
```

### Revealing a Vote

```clarity
(contract-call? .JuryChain reveal-vote
    u1
    true
    0x9876543210abcdef9876543210abcdef9876543210abcdef9876543210abcdef)
```

### Finalizing a Case

```clarity
(contract-call? .JuryChain finalize-case u1)
```

### Querying Case Information

```clarity
(contract-call? .JuryChain get-case u1)
(contract-call? .JuryChain get-verdict u1)
(contract-call? .JuryChain get-case-status u1)
```

## Contract Functions Documentation

### Public Functions

#### create-case
```clarity
(define-public (create-case (defendant principal) (description (string-ascii 500))))
```
Creates a new case with the caller as plaintiff.

**Parameters:**
- `defendant`: Principal address of the defendant
- `description`: Case description (max 500 ASCII characters)

**Returns:** Case ID (uint)

**Errors:**
- `err-invalid-status` (u104): Plaintiff and defendant cannot be the same

---

#### register-as-juror
```clarity
(define-public (register-as-juror (case-id uint)))
```
Registers the caller as a juror for a specific case.

**Parameters:**
- `case-id`: ID of the case to join

**Returns:** Boolean success

**Errors:**
- `err-not-found` (u101): Case does not exist
- `err-case-closed` (u106): Case is already closed
- `err-unauthorized` (u102): Caller is plaintiff or defendant
- `err-already-exists` (u103): Already registered as juror

---

#### commit-vote
```clarity
(define-public (commit-vote (case-id uint) (vote-hash (buff 32))))
```
Submits a cryptographic commitment to a vote.

**Parameters:**
- `case-id`: ID of the case
- `vote-hash`: SHA-256 hash of vote data

**Hash Format:** `SHA256(vote_byte + salt + juror_principal)`
- `vote_byte`: 0x01 for guilty, 0x00 for not guilty
- `salt`: 32-byte random value
- `juror_principal`: Juror's principal address in consensus buffer format

**Returns:** Boolean success

**Errors:**
- `err-not-juror` (u107): Caller is not registered as juror
- `err-case-closed` (u106): Case is closed
- `err-already-voted` (u105): Vote already committed

---

#### reveal-vote
```clarity
(define-public (reveal-vote (case-id uint) (vote bool) (salt (buff 32))))
```
Reveals and verifies a previously committed vote.

**Parameters:**
- `case-id`: ID of the case
- `vote`: True for guilty, false for not guilty
- `salt`: 32-byte random value used in commitment

**Returns:** Boolean success

**Errors:**
- `err-not-juror` (u107): Caller is not registered as juror
- `err-not-found` (u101): Case does not exist
- `err-case-closed` (u106): Case is closed
- `err-already-voted` (u105): Vote already revealed
- `err-invalid-status` (u104): No committed vote found
- `err-unauthorized` (u102): Hash verification failed

---

#### finalize-case
```clarity
(define-public (finalize-case (case-id uint)))
```
Closes the case and determines the final verdict based on vote tallies.

**Parameters:**
- `case-id`: ID of the case to finalize

**Returns:** Verdict (boolean - true for guilty, false for not guilty)

**Authorization:** Only plaintiff or contract owner

**Errors:**
- `err-not-found` (u101): Case does not exist
- `err-unauthorized` (u102): Caller is not authorized
- `err-invalid-status` (u104): Case is not open
- `err-insufficient-jurors` (u108): Not enough votes to finalize

---

#### set-min-jurors
```clarity
(define-public (set-min-jurors (new-min uint)))
```
Updates the minimum number of jurors required to finalize a case.

**Parameters:**
- `new-min`: New minimum juror threshold

**Returns:** Boolean success

**Authorization:** Contract owner only

**Errors:**
- `err-owner-only` (u100): Caller is not contract owner

---

### Read-Only Functions

#### get-case
```clarity
(define-read-only (get-case (case-id uint)))
```
Retrieves complete case information.

**Returns:** Optional case data including all metadata and vote counts

---

#### get-juror-info
```clarity
(define-read-only (get-juror-info (case-id uint) (juror principal)))
```
Retrieves juror participation data for a specific case.

**Returns:** Optional juror data including vote hash, vote, and revelation status

---

#### get-juror-registry
```clarity
(define-read-only (get-juror-registry (juror principal)))
```
Retrieves global juror statistics.

**Returns:** Optional registry data with total cases and active status

---

#### get-case-nonce
```clarity
(define-read-only (get-case-nonce))
```
Returns the current case counter (next case ID will be nonce + 1).

---

#### get-min-jurors
```clarity
(define-read-only (get-min-jurors))
```
Returns the minimum number of jurors required to finalize a case.

---

#### is-juror
```clarity
(define-read-only (is-juror (case-id uint) (juror principal)))
```
Checks if an address is registered as a juror for a specific case.

---

#### get-case-status
```clarity
(define-read-only (get-case-status (case-id uint)))
```
Returns the status of a case ("open" or "closed").

---

#### get-verdict
```clarity
(define-read-only (get-verdict (case-id uint)))
```
Returns the verdict of a closed case (true for guilty, false for not guilty).

---

## Deployment Guide

### Local Development

1. Start Clarinet console:
```bash
cd JuryChain_contract
clarinet console
```

2. Deploy contract in console:
```clarity
::deploy_contract JuryChain
```

3. Run tests:
```bash
clarinet test
```

### Testnet Deployment

1. Configure your wallet in `settings/Devnet.toml` or `settings/Testnet.toml`

2. Deploy to testnet:
```bash
clarinet deployment generate --testnet
clarinet deployment apply --testnet
```

3. Verify deployment:
```bash
clarinet deployment check --testnet
```

### Mainnet Deployment

1. Audit the contract thoroughly
2. Configure mainnet settings in `settings/Mainnet.toml`
3. Deploy:
```bash
clarinet deployment generate --mainnet
clarinet deployment apply --mainnet
```

## Security Notes

### Cryptographic Considerations

- **Salt Randomness**: Use cryptographically secure random number generators for vote salts
- **Hash Preimage Security**: SHA-256 provides strong preimage resistance, protecting committed votes
- **Vote Privacy**: Votes remain private during the commit phase, preventing coordination attacks

### Access Control

- Plaintiffs and defendants cannot serve as jurors on their own cases
- Only the plaintiff or contract owner can finalize a case
- Only the contract owner can modify system parameters

### Best Practices

1. **Vote Salt Management**: Never reuse salts across different votes or cases
2. **Commit-Reveal Timing**: Ensure sufficient time between commit and reveal phases
3. **Quorum Requirements**: Set minimum jurors high enough to prevent manipulation
4. **Case Descriptions**: Avoid including sensitive personal information in on-chain descriptions
5. **Vote Verification**: Always verify that reveal-vote succeeds to ensure vote is counted

### Known Limitations

- Cases cannot be reopened once closed
- No mechanism to remove dishonest jurors who commit but never reveal
- Minimum juror threshold applies globally to all cases
- Vote tallies use simple majority (guilty votes > not guilty votes)
- No time limits on voting phases (must be enforced externally)

### Potential Attack Vectors

1. **Sybil Attacks**: Multiple identities could register as jurors. Consider implementing reputation systems or stake requirements.
2. **Griefing**: Jurors can commit votes but never reveal them. Consider penalties for non-revelation.
3. **Coordination**: Off-chain coordination between jurors could compromise verdict integrity.

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Operation restricted to contract owner |
| u101 | err-not-found | Case does not exist |
| u102 | err-unauthorized | Caller not authorized for this operation |
| u103 | err-already-exists | Entity already exists (e.g., duplicate juror registration) |
| u104 | err-invalid-status | Invalid state for requested operation |
| u105 | err-already-voted | Vote already committed or revealed |
| u106 | err-case-closed | Case is closed and cannot accept new actions |
| u107 | err-not-juror | Caller is not registered as a juror |
| u108 | err-insufficient-jurors | Not enough jurors to finalize case |

## Development Workflow

1. Make changes to `contracts/JuryChain.clar`
2. Run tests: `clarinet test`
3. Check contract locally: `clarinet check`
4. Test in console: `clarinet console`
5. Deploy to testnet for integration testing
6. Audit and deploy to mainnet

## Testing

Run the test suite:
```bash
cd JuryChain_contract
npm test
```

Run specific test file:
```bash
clarinet test tests/JuryChain_test.ts
```

## Contributing

When contributing to this project:

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request with detailed description

## License

This project's license is not specified. Please contact the repository owner for licensing information.

## Support

For issues, questions, or contributions, please open an issue in the repository.

## Version History

- **1.0.0** - Initial release with core jury assembly and voting functionality
