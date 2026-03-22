# Wavelength

Wavelength is a Stacks blockchain smart contract for protecting podcast format and concept intellectual property. It provides on-chain registration, licensing, and dispute resolution for podcast show structures, segment formats, and creative concepts, enabling creators to assert and defend their format IP against cloning.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Contract Architecture](#contract-architecture)
  - [Constants](#constants)
  - [Data Structures](#data-structures)
- [Contract Functions](#contract-functions)
  - [Administrative](#administrative-functions)
  - [Format Registration](#format-registration-functions)
  - [Licensing](#licensing-functions)
  - [Dispute Resolution](#dispute-resolution-functions)
  - [Read-Only Queries](#read-only-query-functions)
- [Error Codes](#error-codes)
- [Fees](#fees)
- [Installation](#installation)
- [Running Tests](#running-tests)
- [Deployment](#deployment)
- [Off-Chain Data and Content Hashes](#off-chain-data-and-content-hashes)
- [License](#license)

---

## Overview

Podcast format theft is difficult to prosecute because formats are not protected by traditional copyright the same way written works are. Wavelength addresses this by allowing podcast creators to register a cryptographic fingerprint of their show format on the Stacks blockchain, establishing a timestamped, immutable record of prior creation.

Creators register a format record that includes show structure metadata and a SHA-256 hash of a full format document stored off-chain. Segment-level details can be registered individually. Ownership can be transferred, licenses can be granted to third parties, and infringement disputes can be filed and adjudicated on-chain.

---

## Features

- **Format Registration** - Register a podcast format with title, description, category, segment structure, episode duration, and a cryptographic hash of the full format document.
- **Segment-Level Protection** - Register individual segment records with timing types, durations, and concept hashes for granular IP coverage.
- **Version Tracking** - Every content hash or metadata update increments an on-chain version counter, preserving an audit trail of format evolution.
- **Ownership Transfer** - Transfer format ownership to another principal when the format is marked as transferable.
- **Flexible Licensing** - Grant exclusive, non-exclusive, or limited licenses to other principals with configurable duration, scope, and fee terms.
- **License Acceptance Flow** - Licenses become active only after the designated licensee accepts and pays any agreed fee directly to the licensor.
- **Format Status Management** - Formats can be suspended (by owner, contract owner, or arbitrator) and reactivated by the owner, or permanently revoked by an authorized arbitrator.
- **Dispute Filing and Resolution** - Format owners can file infringement disputes with evidence hashes. Respondents can submit counter-evidence. Arbitrators resolve disputes on-chain with ruling notes.
- **Arbitrator Management** - The contract owner can add or remove trusted arbitrators to decentralize dispute resolution.
- **Treasury Management** - Registration and dispute fees accumulate in the contract treasury and can be withdrawn by the contract owner.
- **Rich Query Layer** - Read-only functions expose all registered data without transaction costs.

---

## Contract Architecture

### Constants

| Constant | Value | Description |
|---|---|---|
| `REGISTRATION-FEE` | 5,000,000 uSTX (5 STX) | Fee to register a new format |
| `DISPUTE-FEE` | 2,000,000 uSTX (2 STX) | Fee to file an infringement dispute |
| `BLOCKS-PER-YEAR` | 52,560 | Approximate blocks per year at ~10 min/block |
| `STATUS-ACTIVE` | `u1` | Format is active |
| `STATUS-SUSPENDED` | `u2` | Format is suspended |
| `STATUS-REVOKED` | `u3` | Format is permanently revoked |
| `DISPUTE-OPEN` | `u1` | Dispute awaiting resolution |
| `DISPUTE-UPHELD` | `u2` | Dispute resolved in claimant's favor |
| `DISPUTE-DISMISSED` | `u3` | Dispute dismissed |
| `LICENSE-EXCLUSIVE` | `u1` | Exclusive license type |
| `LICENSE-NON-EXCLUSIVE` | `u2` | Non-exclusive license type |
| `LICENSE-LIMITED` | `u3` | Limited license type |

### Data Structures

**formats** - Core format registration record keyed by `format-id`.

| Field | Type | Description |
|---|---|---|
| `owner` | `principal` | Current format owner |
| `title` | `string-ascii 128` | Format title |
| `description` | `string-ascii 512` | Format description |
| `content-hash` | `string-ascii 64` | SHA-256 hex digest of the off-chain format document |
| `category` | `string-ascii 32` | Format category (e.g. interview, narrative, panel, solo, hybrid, other) |
| `segment-types` | `string-ascii 256` | Comma-separated list of segment type labels |
| `episode-duration` | `uint` | Typical episode duration in minutes |
| `segment-count` | `uint` | Number of defined segments (max 50) |
| `registered-at` | `uint` | Block height at registration |
| `updated-at` | `uint` | Block height of last update |
| `status` | `uint` | Current status code |
| `transferable` | `bool` | Whether ownership transfer is permitted |
| `version` | `uint` | Incremented on every update |

**segments** - Detailed segment record keyed by `format-id` and `segment-index`.

| Field | Type | Description |
|---|---|---|
| `name` | `string-ascii 64` | Segment name |
| `description` | `string-ascii 256` | Segment description |
| `timing-type` | `string-ascii 16` | One of: fixed, variable, optional |
| `duration-sec` | `uint` | Duration in seconds (0 = variable) |
| `concept-hash` | `string-ascii 64` | SHA-256 hex digest of segment concept notes |

**licenses** - License record keyed by `license-id`.

| Field | Type | Description |
|---|---|---|
| `format-id` | `uint` | Associated format |
| `licensor` | `principal` | Format owner granting the license |
| `licensee` | `principal` | Entity receiving the license |
| `license-type` | `uint` | License type constant |
| `expires-at` | `uint` | Block height of expiry (0 = perpetual) |
| `granted-at` | `uint` | Block height when granted |
| `fee-paid` | `uint` | Fee paid by licensee in uSTX |
| `scope` | `string-ascii 128` | Permitted territory or platform |
| `active` | `bool` | Whether the license is currently active |

**disputes** - Dispute record keyed by `dispute-id`.

| Field | Type | Description |
|---|---|---|
| `format-id` | `uint` | Disputed format |
| `claimant` | `principal` | Format owner who filed the dispute |
| `respondent` | `principal` | Accused infringer |
| `evidence-hash` | `string-ascii 64` | SHA-256 hex digest of the evidence document |
| `description` | `string-ascii 512` | Description of the alleged infringement |
| `filed-at` | `uint` | Block height when filed |
| `resolved-at` | `uint` | Block height of resolution (0 if open) |
| `status` | `uint` | Dispute status code |
| `ruling-notes` | `string-ascii 256` | Arbitrator ruling notes |

---

## Contract Functions

### Administrative Functions

#### `add-arbitrator`

```
(add-arbitrator (addr principal)) -> (response bool uint)
```

Adds a trusted arbitrator who can suspend formats, revoke formats, and resolve disputes. Only callable by the contract owner.

| Parameter | Type | Description |
|---|---|---|
| `addr` | `principal` | Address of the arbitrator to add |

---

#### `remove-arbitrator`

```
(remove-arbitrator (addr principal)) -> (response bool uint)
```

Removes an arbitrator by setting their active status to false. Only callable by the contract owner.

| Parameter | Type | Description |
|---|---|---|
| `addr` | `principal` | Address of the arbitrator to remove |

---

#### `withdraw-treasury`

```
(withdraw-treasury (amount uint)) -> (response bool uint)
```

Transfers accumulated fee revenue from the contract treasury to the contract owner's address. Only callable by the contract owner.

| Parameter | Type | Description |
|---|---|---|
| `amount` | `uint` | Amount in uSTX to withdraw (must not exceed treasury balance) |

---

### Format Registration Functions

#### `register-format`

```
(register-format
  (title            (string-ascii 128))
  (description      (string-ascii 512))
  (content-hash     (string-ascii 64))
  (category         (string-ascii 32))
  (segment-types    (string-ascii 256))
  (episode-duration uint)
  (segment-count    uint)
  (transferable     bool)
) -> (response uint uint)
```

Registers a new podcast format on-chain. Requires a 5 STX registration fee paid by the caller. Returns the assigned `format-id` on success.

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 128` | Name of the podcast format |
| `description` | `string-ascii 512` | Description of the format concept |
| `content-hash` | `string-ascii 64` | SHA-256 hex digest of the full format document (must be exactly 64 characters) |
| `category` | `string-ascii 32` | Format category |
| `segment-types` | `string-ascii 256` | Comma-separated segment type labels |
| `episode-duration` | `uint` | Typical episode length in minutes (must be > 0) |
| `segment-count` | `uint` | Number of segments in the format (1 to 50) |
| `transferable` | `bool` | Whether ownership transfer is allowed |

---

#### `register-segment`

```
(register-segment
  (format-id     uint)
  (segment-index uint)
  (name          (string-ascii 64))
  (description   (string-ascii 256))
  (timing-type   (string-ascii 16))
  (duration-sec  uint)
  (concept-hash  (string-ascii 64))
) -> (response bool uint)
```

Registers detailed metadata for a specific segment within an active format. Can only be called by the format owner. The `segment-index` must be less than the registered `segment-count`.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the parent format |
| `segment-index` | `uint` | Zero-based index of the segment |
| `name` | `string-ascii 64` | Segment name |
| `description` | `string-ascii 256` | Segment description |
| `timing-type` | `string-ascii 16` | One of: fixed, variable, optional |
| `duration-sec` | `uint` | Segment duration in seconds (0 for variable) |
| `concept-hash` | `string-ascii 64` | SHA-256 hex digest of segment concept notes |

---

#### `update-content-hash`

```
(update-content-hash
  (format-id    uint)
  (content-hash (string-ascii 64))
) -> (response bool uint)
```

Updates the off-chain content hash for a format after the format document has been revised. Increments the version counter. Only callable by the format owner on an active format.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the format to update |
| `content-hash` | `string-ascii 64` | New SHA-256 hex digest (exactly 64 characters) |

---

#### `update-format-metadata`

```
(update-format-metadata
  (format-id        uint)
  (title            (string-ascii 128))
  (description      (string-ascii 512))
  (category         (string-ascii 32))
  (segment-types    (string-ascii 256))
  (episode-duration uint)
) -> (response bool uint)
```

Updates the mutable metadata fields of an active format. Increments the version counter. Only callable by the format owner.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the format to update |
| `title` | `string-ascii 128` | Updated title |
| `description` | `string-ascii 512` | Updated description |
| `category` | `string-ascii 32` | Updated category |
| `segment-types` | `string-ascii 256` | Updated segment type list |
| `episode-duration` | `uint` | Updated episode duration in minutes |

---

#### `transfer-format`

```
(transfer-format (format-id uint) (new-owner principal)) -> (response bool uint)
```

Transfers ownership of a format to another principal. The format must have `transferable` set to true and must be active. Only callable by the current format owner.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the format to transfer |
| `new-owner` | `principal` | Address of the new owner (must differ from caller) |

---

#### `suspend-format`

```
(suspend-format (format-id uint)) -> (response bool uint)
```

Sets a format status to suspended. Callable by the format owner, the contract owner, or any active arbitrator.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the format to suspend |

---

#### `reactivate-format`

```
(reactivate-format (format-id uint)) -> (response bool uint)
```

Restores a suspended format to active status. Only callable by the format owner.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the suspended format to reactivate |

---

#### `revoke-format`

```
(revoke-format (format-id uint)) -> (response bool uint)
```

Permanently revokes a format. This action is irreversible. Only callable by the contract owner or an active arbitrator.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the format to revoke |

---

### Licensing Functions

#### `grant-license`

```
(grant-license
  (format-id      uint)
  (licensee       principal)
  (license-type   uint)
  (duration-years uint)
  (fee            uint)
  (scope          (string-ascii 128))
) -> (response uint uint)
```

Creates a license offer for a designated licensee. The license is inactive until the licensee calls `accept-license`. Returns the assigned `license-id`. Only callable by the format owner on an active format.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the format to license |
| `licensee` | `principal` | Address of the intended licensee |
| `license-type` | `uint` | `u1` (exclusive), `u2` (non-exclusive), or `u3` (limited) |
| `duration-years` | `uint` | License duration in years (0 = perpetual) |
| `fee` | `uint` | Informational agreed fee in uSTX (enforced at acceptance) |
| `scope` | `string-ascii 128` | Permitted territory or platform description |

---

#### `accept-license`

```
(accept-license (license-id uint) (fee uint)) -> (response bool uint)
```

Activates a license by the designated licensee. If `fee` is greater than zero, the amount is transferred directly from the licensee to the licensor. Only callable by the named licensee.

| Parameter | Type | Description |
|---|---|---|
| `license-id` | `uint` | ID of the license to accept |
| `fee` | `uint` | Fee amount in uSTX to pay the licensor (0 for gratis licenses) |

---

#### `revoke-license`

```
(revoke-license (license-id uint)) -> (response bool uint)
```

Deactivates an active license. Only callable by the licensor.

| Parameter | Type | Description |
|---|---|---|
| `license-id` | `uint` | ID of the license to revoke |

---

#### `is-license-valid`

```
(is-license-valid (license-id uint)) -> bool
```

Read-only function that returns true if a license is active and has not expired.

| Parameter | Type | Description |
|---|---|---|
| `license-id` | `uint` | ID of the license to check |

---

### Dispute Resolution Functions

#### `file-dispute`

```
(file-dispute
  (format-id     uint)
  (respondent    principal)
  (evidence-hash (string-ascii 64))
  (description   (string-ascii 512))
) -> (response uint uint)
```

Files an infringement dispute against a respondent. Requires a 2 STX dispute fee. Returns the assigned `dispute-id`. Only callable by the format owner.

| Parameter | Type | Description |
|---|---|---|
| `format-id` | `uint` | ID of the format allegedly infringed |
| `respondent` | `principal` | Address of the accused party |
| `evidence-hash` | `string-ascii 64` | SHA-256 hex digest of the off-chain evidence document |
| `description` | `string-ascii 512` | Description of the alleged infringement |

---

#### `respond-to-dispute`

```
(respond-to-dispute
  (dispute-id    uint)
  (evidence-hash (string-ascii 64))
) -> (response bool uint)
```

Allows the respondent to submit a counter-evidence hash. Updates the dispute record with the respondent's evidence. Only callable by the named respondent on an open dispute.

| Parameter | Type | Description |
|---|---|---|
| `dispute-id` | `uint` | ID of the dispute to respond to |
| `evidence-hash` | `string-ascii 64` | SHA-256 hex digest of the respondent's counter-evidence document |

---

#### `resolve-dispute`

```
(resolve-dispute
  (dispute-id   uint)
  (upheld       bool)
  (ruling-notes (string-ascii 256))
) -> (response bool uint)
```

Closes an open dispute with a ruling. Setting `upheld` to true marks the dispute as upheld in the claimant's favor; false dismisses it. Only callable by the contract owner or an active arbitrator.

| Parameter | Type | Description |
|---|---|---|
| `dispute-id` | `uint` | ID of the dispute to resolve |
| `upheld` | `bool` | True to uphold the claimant's claim, false to dismiss |
| `ruling-notes` | `string-ascii 256` | Arbitrator notes on the ruling |

---

### Read-Only Query Functions

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-format` | `(format-id uint)` | `(optional {format record})` | Returns full format record |
| `get-segment` | `(format-id uint) (segment-index uint)` | `(optional {segment record})` | Returns segment record |
| `get-license` | `(license-id uint)` | `(optional {license record})` | Returns license record |
| `get-dispute` | `(dispute-id uint)` | `(optional {dispute record})` | Returns dispute record |
| `get-owner-formats` | `(owner principal)` | `{format-ids: (list 50 uint)}` | Returns list of format IDs owned by an address |
| `get-format-licenses` | `(format-id uint)` | `{license-ids: (list 100 uint)}` | Returns list of license IDs for a format |
| `get-format-disputes` | `(format-id uint)` | `{dispute-ids: (list 50 uint)}` | Returns list of dispute IDs for a format |
| `get-contract-stats` | none | `{stats record}` | Returns global counters and treasury balance |
| `get-format-status` | `(format-id uint)` | `(response uint uint)` | Returns the status code for a format |
| `is-format-owner-check` | `(format-id uint) (addr principal)` | `bool` | Returns true if addr owns the format |
| `get-arbitrator-status` | `(addr principal)` | `{active: bool, added-at: uint}` | Returns arbitrator record for an address |
| `get-registration-fee` | none | `uint` | Returns the current registration fee in uSTX |
| `get-dispute-fee` | none | `uint` | Returns the current dispute filing fee in uSTX |

---

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u100` | `ERR-NOT-OWNER` | Caller is not the contract owner |
| `u101` | `ERR-NOT-AUTHORIZED` | Caller is not authorized for this action |
| `u102` | `ERR-ALREADY-REGISTERED` | Resource is already registered |
| `u103` | `ERR-NOT-FOUND` | Requested resource was not found |
| `u104` | `ERR-INVALID-PARAMS` | One or more parameters are invalid |
| `u105` | `ERR-ALREADY-LICENSED` | License is already active |
| `u106` | `ERR-LICENSE-NOT-FOUND` | License record does not exist |
| `u107` | `ERR-DISPUTE-EXISTS` | A dispute already exists for this resource |
| `u108` | `ERR-DISPUTE-NOT-FOUND` | Dispute record does not exist |
| `u109` | `ERR-DISPUTE-RESOLVED` | Dispute has already been resolved |
| `u110` | `ERR-NOT-CLAIMANT` | Caller is not the dispute claimant |
| `u111` | `ERR-EXPIRED` | Resource has expired |
| `u112` | `ERR-TRANSFER-NOT-ALLOWED` | Format is not marked as transferable |

---

## Fees

| Action | Fee |
|---|---|
| Register a format | 5 STX (5,000,000 uSTX) |
| File an infringement dispute | 2 STX (2,000,000 uSTX) |

Registration and dispute fees accumulate in the contract treasury. The contract owner can withdraw the treasury balance at any time using `withdraw-treasury`. License fees are paid peer-to-peer directly from licensee to licensor at the time of `accept-license` and do not pass through the treasury.

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for test suite tooling)
- A [Hiro Wallet](https://wallet.hiro.so/) or compatible Stacks wallet for mainnet/testnet deployment

### Install Clarinet

On macOS with Homebrew:

```
brew install clarinet
```

On Linux or Windows with Cargo:

```
cargo install clarinet
```

Verify the installation:

```
clarinet --version
```

### Clone the Repository

```
git clone https://github.com/your-org/wavelength.git
cd wavelength
```

### Project Structure

```
wavelength/
  contracts/
    wavelength.clar
  tests/
    wavelength.test.ts
  Clarinet.toml
  README.md
```

### Initialize the Project (if starting from scratch)

If you are integrating the contract into an existing Clarinet project:

```
clarinet new wavelength
cd wavelength
```

Copy `wavelength.clar` into the `contracts/` directory and register it in `Clarinet.toml`:

```toml
[contracts.wavelength]
path = "contracts/wavelength.clar"
clarity_version = 3
epoch = "3.0"
```

---

## Running Tests

Clarinet ships with a built-in test runner backed by Deno. Run the full test suite with:

```
clarinet test
```

To run tests with verbose output:

```
clarinet test --reporter verbose
```

To check the contract for syntax errors and type issues without running tests:

```
clarinet check
```

To open an interactive REPL session against the contract:

```
clarinet console
```

Example REPL session:

```
>> (contract-call? .wavelength get-registration-fee)
u5000000

>> (contract-call? .wavelength get-contract-stats)
{current-block: u0, next-dispute-id: u1, next-format-id: u1, next-license-id: u1, total-formats: u0, total-licenses: u0, treasury-balance: u0}
```

---

## Deployment

### Deploy to Testnet

1. Configure your deployer account in `~/.stacks/config.toml` or set the `STACKS_PRIVATE_KEY` environment variable.

2. Ensure your testnet wallet has sufficient STX for deployment gas. Testnet STX can be obtained from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Deploy using Clarinet:

```
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

4. Confirm deployment by looking up the contract on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Deploy to Mainnet

1. Ensure your mainnet wallet holds enough STX to cover the deployment transaction fee (varies by contract size; typically 1-5 STX).

2. Generate and review the deployment plan:

```
clarinet deployments generate --mainnet
```

3. Inspect the generated plan in `deployments/default.mainnet-plan.yaml` before applying.

4. Apply the deployment:

```
clarinet deployments apply --mainnet
```

5. Confirm the deployed contract address on the [Stacks Mainnet Explorer](https://explorer.hiro.so/).

### Post-Deployment Configuration

After deployment, the contract owner should:

1. **Add arbitrators** - Call `add-arbitrator` for each trusted dispute resolution party.
2. **Verify read-only functions** - Call `get-contract-stats` to confirm the contract state is initialized correctly.
3. **Document the contract address** - Record the deployed principal (e.g., `ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.wavelength`) for integration with front-end tooling.

---

## Off-Chain Data and Content Hashes

Wavelength stores only cryptographic commitments to format documents on-chain. The actual format document, segment concept notes, and dispute evidence must be stored off-chain and referenced by their SHA-256 hex digest.

**Generating a content hash:**

```bash
sha256sum your-format-document.pdf | awk '{print $1}'
```

Or in Node.js:

```js
const crypto = require("crypto");
const fs = require("fs");

const hash = crypto
  .createHash("sha256")
  .update(fs.readFileSync("your-format-document.pdf"))
  .digest("hex");

console.log(hash); // 64-character hex string
```

Recommended storage backends for off-chain documents:

- [IPFS](https://ipfs.tech/) - Decentralized, content-addressed storage
- [Gaia](https://docs.stacks.co/gaia/overview) - Stacks native user-controlled storage
- [Arweave](https://www.arweave.org/) - Permanent decentralized storage

Retain both the document and its hash. If the document is ever requested as evidence, you must be able to produce the original file that matches the registered hash.

---

## License

This project is released under the MIT License. See `LICENSE` for details.