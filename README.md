# TenantChain

Residential building governance with token-weighted tenant participation and shared treasury management for property decisions.

TenantChain is a Clarity smart contract deployed on the Stacks blockchain that empowers tenants to govern their residential building collectively. Governance tokens represent voting power, allowing tenants to propose and vote on property decisions, manage a shared treasury, and transparently execute approved spending — all enforced on-chain without intermediaries.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

**Token-Weighted Governance**
Each tenant receives fungible governance tokens (`tenant-token`) upon registration. Voting power is directly proportional to token holdings, ensuring that tenants with greater stake in the building have correspondingly greater influence over decisions.

**Tenant Registry**
The contract owner maintains an on-chain registry of tenants, each identified by their Stacks principal address, unit number, token balance, join date, and cumulative treasury contributions.

**Proposal Lifecycle**
Any active tenant holding at least the minimum token threshold can submit governance proposals with a title, description, category, funding amount, and recipient. Proposals follow a strict lifecycle: `active` -> `approved` or `rejected` -> `executed`.

**Configurable Voting Period**
Each proposal runs for a fixed voting window of 1,008 blocks (approximately one week at a 10-minute block time). Votes cast after the end block are rejected.

**Quorum and Approval Thresholds**
A proposal passes only when:
- At least 20% of the total token supply participates in the vote (quorum), and
- More than 50% of votes cast are in favour (simple majority).

**Shared Treasury**
Tenants contribute STX to a shared treasury held by the contract. Approved proposals can release treasury funds to a specified recipient without requiring any trusted third party.

**Token Transfers**
Tenants may transfer governance tokens to one another, enabling voluntary delegation of voting power.

**Transparent Audit Trail**
Every treasury disbursement is permanently recorded in an on-chain transaction history map, accessible to anyone.

---

## Technical Specifications

| Parameter               | Value                                      |
|-------------------------|--------------------------------------------|
| Blockchain              | Stacks                                     |
| Language                | Clarity 3                                  |
| Epoch                   | Latest                                     |
| Fungible Token          | `tenant-token`                             |
| Voting Period           | 1,008 blocks (~1 week)                     |
| Minimum Token to Vote   | 1 token                                    |
| Quorum Requirement      | 20% of total token supply                  |
| Approval Threshold      | >50% of votes cast                         |
| Max Tokens per Tenant   | 1,000 tokens                               |
| Native Currency         | STX (for treasury contributions)           |
| Testing Framework       | Vitest + Clarinet SDK                      |
| Clarinet SDK Version    | @hirosystems/clarinet-sdk ^3.6.0           |

### Error Codes

| Code | Constant                  | Meaning                                             |
|------|---------------------------|-----------------------------------------------------|
| u100 | `err-owner-only`          | Caller is not the contract owner                   |
| u101 | `err-not-found`           | Requested record does not exist                    |
| u102 | `err-already-voted`       | Caller has already cast a vote on this proposal    |
| u103 | `err-proposal-not-active` | Proposal is not in an actionable state             |
| u104 | `err-insufficient-funds`  | Treasury balance too low or sender balance too low |
| u105 | `err-unauthorized`        | Caller lacks required token balance                |
| u106 | `err-invalid-amount`      | Amount is zero or exceeds allowed maximum          |
| u107 | `err-proposal-ended`      | Voting period for the proposal has closed          |
| u108 | `err-already-tenant`      | Address is already registered as a tenant          |
| u109 | `err-not-tenant`          | Address is not an active tenant                    |
| u110 | `err-invalid-param`       | A parameter value is out of acceptable range       |
| u111 | `err-self-transfer`       | Sender and recipient are the same address          |
| u112 | `err-transfer-failed`     | Token or STX transfer failed                       |

### Data Structures

**Tenant Record**
```
{
  is-active:     bool,
  unit-number:   string-ascii(10),
  token-balance: uint,
  joined-at:     uint,          ;; burn-block-height at registration
  contributions: uint           ;; cumulative STX contributed to treasury
}
```

**Proposal Record**
```
{
  proposer:       principal,
  title:          string-ascii(100),
  description:    string-ascii(500),
  category:       string-ascii(30),
  funding-amount: uint,
  recipient:      principal,
  votes-for:      uint,
  votes-against:  uint,
  status:         string-ascii(20),   ;; "active" | "approved" | "rejected" | "executed"
  created-at:     uint,
  end-block:      uint
}
```

**Vote Record**
```
{
  vote-for: bool,
  weight:   uint    ;; token balance of voter at time of vote
}
```

**Treasury Transaction Record**
```
{
  proposal-id: uint,
  recipient:   principal,
  amount:      uint,
  executed-at: uint
}
```

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) v18 or later
- [npm](https://www.npmjs.com/) v9 or later

### Clone the Repository

```bash
git clone <repository-url>
cd TenantChain/TenantChain_contract
```

### Install Test Dependencies

```bash
npm install
```

### Verify the Contract

Use Clarinet to check the contract for syntax and type errors:

```bash
clarinet check
```

### Run Tests

```bash
npm test
```

Run tests with coverage and cost reports:

```bash
npm run test:report
```

Watch for file changes and re-run tests automatically:

```bash
npm run test:watch
```

---

## Usage Examples

The following examples use the Clarinet console (`clarinet console`) for interactive exploration. In production, use the Stacks CLI or a compatible wallet/SDK to broadcast transactions.

### Register a Tenant

Only the contract owner can register tenants. Each tenant receives an initial allocation of governance tokens (1 to 1,000).

```clarity
(contract-call? .TenantChain register-tenant
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  "4B"
  u100)
;; Returns (ok u100) on success
```

### Contribute to the Treasury

An active tenant sends STX to the shared building treasury.

```clarity
(contract-call? .TenantChain contribute-to-treasury u5000000)
;; Amount is in micro-STX (1 STX = 1,000,000 uSTX)
;; Returns (ok u5000000) on success
```

### Create a Proposal

An active tenant proposes a building maintenance expenditure.

```clarity
(contract-call? .TenantChain create-proposal
  "Lobby Renovation"
  "Replace lobby flooring and repaint walls to improve common area quality"
  "maintenance"
  u2000000
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)
;; Returns (ok u1) where u1 is the assigned proposal ID
```

### Cast a Vote

An active tenant votes on proposal ID 1. The vote is weighted by the tenant's current token balance.

```clarity
;; Vote in favour
(contract-call? .TenantChain cast-vote u1 true)

;; Vote against
(contract-call? .TenantChain cast-vote u1 false)

;; Returns (ok <weight>) where weight is the voter's token balance
```

### Finalize a Proposal

Anyone can call this after the voting period ends to record the outcome.

```clarity
(contract-call? .TenantChain finalize-proposal u1)
;; Returns (ok true) if approved, (ok false) if rejected
```

### Execute an Approved Proposal

Anyone can call this to release treasury funds for an approved proposal.

```clarity
(contract-call? .TenantChain execute-proposal u1)
;; Returns (ok <amount-disbursed>) on success
```

### Transfer Tokens

A tenant transfers governance tokens to another tenant, delegating voting power.

```clarity
(contract-call? .TenantChain transfer-tokens
  u50
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)
;; Returns (ok u50) on success
```

### Query Voting Status

Check the real-time voting status for a proposal.

```clarity
(contract-call? .TenantChain get-voting-status u1)
;; Returns (ok { status, votes-for, votes-against, total-voted,
;;               quorum-required, quorum-reached, blocks-remaining })
```

---

## Contract Functions Documentation

### Public Functions (Write Operations)

---

#### `register-tenant`

Registers a new tenant and mints governance tokens to their address.

**Access:** Contract owner only

**Parameters:**

| Name             | Type                 | Description                                     |
|------------------|----------------------|-------------------------------------------------|
| `tenant`         | `principal`          | Stacks address of the tenant to register        |
| `unit-number`    | `string-ascii(10)`   | Unit or apartment identifier (e.g., "3A")       |
| `initial-tokens` | `uint`               | Governance tokens to mint (1 to 1,000)          |

**Returns:** `(ok uint)` — the number of tokens minted

**Errors:** `err-owner-only`, `err-already-tenant`, `err-invalid-amount`

---

#### `deactivate-tenant`

Marks a tenant as inactive. The tenant's tokens remain but they can no longer vote, propose, or contribute to the treasury.

**Access:** Contract owner only

**Parameters:**

| Name     | Type        | Description                          |
|----------|-------------|--------------------------------------|
| `tenant` | `principal` | Stacks address of the tenant         |

**Returns:** `(ok true)`

**Errors:** `err-owner-only`, `err-not-found`, `err-not-tenant`

---

#### `mint-tokens`

Mints additional governance tokens to an existing active tenant. Useful for rewarding participation or adjusting allocations. The tenant's total balance cannot exceed the 1,000-token cap.

**Access:** Contract owner only

**Parameters:**

| Name     | Type        | Description                              |
|----------|-------------|------------------------------------------|
| `tenant` | `principal` | Stacks address of the active tenant      |
| `amount` | `uint`      | Number of tokens to mint (must be > 0)  |

**Returns:** `(ok uint)` — tokens minted

**Errors:** `err-owner-only`, `err-not-found`, `err-not-tenant`, `err-invalid-amount`

---

#### `transfer-tokens`

Transfers governance tokens from the calling tenant to another registered tenant. Both addresses must be active. This effectively delegates voting weight.

**Access:** Active tenants only (self-transfers not permitted)

**Parameters:**

| Name        | Type        | Description                          |
|-------------|-------------|--------------------------------------|
| `amount`    | `uint`      | Number of tokens to transfer         |
| `recipient` | `principal` | Stacks address of the receiving tenant |

**Returns:** `(ok uint)` — tokens transferred

**Errors:** `err-not-tenant`, `err-not-found`, `err-self-transfer`, `err-invalid-amount`, `err-insufficient-funds`, `err-transfer-failed`

---

#### `contribute-to-treasury`

Sends STX from the calling tenant to the contract-held treasury. The tenant's cumulative contribution is tracked on-chain.

**Access:** Active tenants only

**Parameters:**

| Name     | Type   | Description                                              |
|----------|--------|----------------------------------------------------------|
| `amount` | `uint` | Amount in micro-STX to contribute (must be > 0)         |

**Returns:** `(ok uint)` — amount contributed

**Errors:** `err-not-tenant`, `err-invalid-amount`

---

#### `create-proposal`

Submits a new governance proposal. The requested funding cannot exceed the current treasury balance. The voting window is set to the current burn block height plus 1,008 blocks.

**Access:** Active tenants with at least 1 token

**Parameters:**

| Name              | Type                  | Description                                           |
|-------------------|-----------------------|-------------------------------------------------------|
| `title`           | `string-ascii(100)`   | Short descriptive title                               |
| `description`     | `string-ascii(500)`   | Detailed description of the proposal                 |
| `category`        | `string-ascii(30)`    | Classification (e.g., "maintenance", "security")     |
| `funding-amount`  | `uint`                | STX (in uSTX) requested from the treasury            |
| `recipient`       | `principal`           | Address to receive funds if approved and executed    |

**Returns:** `(ok uint)` — the new proposal ID

**Errors:** `err-not-tenant`, `err-unauthorized`, `err-insufficient-funds`

---

#### `cast-vote`

Records a token-weighted vote on an active proposal. Each tenant may vote only once per proposal. The vote weight equals the tenant's token balance at the time of voting.

**Access:** Active tenants with at least 1 token

**Parameters:**

| Name          | Type   | Description                             |
|---------------|--------|-----------------------------------------|
| `proposal-id` | `uint` | ID of the proposal to vote on           |
| `vote-for`    | `bool` | `true` to vote in favour, `false` against |

**Returns:** `(ok uint)` — the vote weight applied

**Errors:** `err-not-found`, `err-not-tenant`, `err-proposal-not-active`, `err-proposal-ended`, `err-already-voted`, `err-unauthorized`

---

#### `finalize-proposal`

Evaluates a proposal after its voting period has ended and sets the final status to `approved` or `rejected`. Can be called by anyone. A proposal is approved only if both the quorum and majority conditions are satisfied.

**Access:** Anyone

**Parameters:**

| Name          | Type   | Description              |
|---------------|--------|--------------------------|
| `proposal-id` | `uint` | ID of the proposal       |

**Returns:** `(ok bool)` — `true` if approved, `false` if rejected

**Errors:** `err-not-found`, `err-proposal-not-active`

---

#### `execute-proposal`

Releases treasury funds to the proposal's recipient for an approved proposal and marks it as `executed`. Records the disbursement in the treasury transaction history.

**Access:** Anyone

**Parameters:**

| Name          | Type   | Description              |
|---------------|--------|--------------------------|
| `proposal-id` | `uint` | ID of the approved proposal |

**Returns:** `(ok uint)` — amount disbursed in uSTX

**Errors:** `err-not-found`, `err-proposal-not-active`, `err-insufficient-funds`

---

### Read-Only Functions (Query Operations)

---

#### `get-tenant`

Retrieves all stored information for a tenant address.

```clarity
(contract-call? .TenantChain get-tenant 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns (ok (some { is-active, unit-number, token-balance, joined-at, contributions }))
;; Returns (ok none) if address is not registered
```

---

#### `is-tenant-active`

Returns whether an address is currently an active tenant.

```clarity
(contract-call? .TenantChain is-tenant-active 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns (ok true) or (ok false)
```

---

#### `get-proposal`

Retrieves all fields of a proposal by ID.

```clarity
(contract-call? .TenantChain get-proposal u1)
;; Returns (ok (some { proposer, title, description, category, funding-amount,
;;                     recipient, votes-for, votes-against, status, created-at, end-block }))
```

---

#### `get-vote`

Returns a tenant's vote record for a specific proposal, including the direction and weight.

```clarity
(contract-call? .TenantChain get-vote u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns (ok (some { vote-for, weight })) or (ok none) if no vote exists
```

---

#### `get-voting-status`

Returns a comprehensive snapshot of a proposal's current voting state.

```clarity
(contract-call? .TenantChain get-voting-status u1)
;; Returns (ok { status, votes-for, votes-against, total-voted,
;;               quorum-required, quorum-reached, blocks-remaining })
```

---

#### `get-treasury-balance`

Returns the current STX balance tracked in the treasury data variable.

```clarity
(contract-call? .TenantChain get-treasury-balance)
;; Returns (ok uint) in micro-STX
```

---

#### `get-total-token-supply`

Returns the total number of governance tokens currently in circulation.

```clarity
(contract-call? .TenantChain get-total-token-supply)
;; Returns (ok uint)
```

---

#### `get-proposal-count`

Returns the total number of proposals ever created.

```clarity
(contract-call? .TenantChain get-proposal-count)
;; Returns (ok uint)
```

---

#### `get-token-balance`

Returns the governance token balance for any address via the fungible token interface.

```clarity
(contract-call? .TenantChain get-token-balance 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns (ok uint)
```

---

#### `get-treasury-transaction`

Retrieves a treasury disbursement record by its sequential transaction ID.

```clarity
(contract-call? .TenantChain get-treasury-transaction u1)
;; Returns (ok (some { proposal-id, recipient, amount, executed-at }))
```

---

#### `get-transaction-count`

Returns the total number of treasury disbursements executed.

```clarity
(contract-call? .TenantChain get-transaction-count)
;; Returns (ok uint)
```

---

## Deployment Guide

### Local Development with Clarinet

1. Open an interactive Clarinet console from the contract directory:

   ```bash
   cd TenantChain_contract
   clarinet console
   ```

2. The deployer account is automatically set as the contract owner. Register the first tenant:

   ```clarity
   (contract-call? .TenantChain register-tenant 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5 "1A" u100)
   ```

3. Advance the simnet by blocks to simulate the passage of time during testing:

   ```clarity
   ::advance_burn_chain_tip 1010
   ```

### Testnet Deployment

1. Install and configure the Stacks CLI with a funded testnet account.

2. Deploy the contract using Clarinet:

   ```bash
   clarinet deployments apply --testnet
   ```

   Or broadcast manually via the Stacks CLI:

   ```bash
   stacks-cli deploy-contract \
     --contract-name TenantChain \
     --contract-file contracts/TenantChain.clar \
     --network testnet \
     --fee 2000
   ```

3. After deployment, note the contract identifier in the format:
   `<deployer-address>.TenantChain`

4. The deploying address becomes the immutable `contract-owner`. There is no ownership transfer mechanism, so use a secure, long-term key.

### Mainnet Deployment

1. Ensure the contract has been thoroughly tested on testnet.

2. Set the network flag to `mainnet` in the Clarinet deployment configuration, or use:

   ```bash
   clarinet deployments apply --mainnet
   ```

3. Verify the deployment by querying an initial read-only function:

   ```bash
   stacks-cli call-read-only \
     --contract-address <deployer-address> \
     --contract-name TenantChain \
     --function-name get-proposal-count \
     --network mainnet
   ```

4. Register tenants and seed the treasury before any governance activity begins.

### Post-Deployment Checklist

- [ ] Contract deployed and verified on-chain
- [ ] All tenant addresses registered with appropriate token allocations
- [ ] Initial treasury funded by tenant contributions
- [ ] At least one test proposal created and finalized to confirm the full lifecycle works
- [ ] Read-only queries returning expected values for all registered tenants

---

## Security Notes

**Immutable Contract Owner**
The `contract-owner` is captured at deploy time as `tx-sender` and cannot be changed. Losing access to the deployer key permanently revokes administrative functions (tenant registration, token minting, deactivation). Use a hardware wallet or multi-sig setup for the deploying account.

**No Re-entrancy Risk**
Clarity's execution model does not allow re-entrant calls. STX transfers within `contribute-to-treasury` and `execute-proposal` complete atomically as part of the transaction.

**Vote Weight Captured at Vote Time**
A tenant's vote weight is the token balance at the moment `cast-vote` is called, not at proposal creation or finalization. Tenants who transfer tokens after voting do not retroactively change the recorded weight, but the recipient gains increased weight for any future votes.

**Treasury Balance Consistency**
The contract tracks treasury funds in a data variable (`total-treasury-funds`) that is updated on contributions and disbursements. This variable is used for proposal validation and disbursement. It is the authoritative source for available funds, not a raw `stx-get-balance` query.

**Proposal Funding Checked at Creation and Execution**
The requested funding amount is validated against the treasury balance both when a proposal is created and again when it is executed. This prevents execution if the treasury has been depleted by concurrent proposals.

**One Vote Per Tenant Per Proposal**
Duplicate votes are rejected by checking the `votes` map before recording. Token transfers between accounts do not allow an effective second vote because each principal can only appear once as a voter.

**Max Token Cap Enforcement**
No single tenant can hold more than 1,000 governance tokens. This cap is enforced on both initial minting and subsequent top-ups, preventing extreme concentration of voting power.

**Deactivated Tenants**
Deactivated tenants cannot create proposals, cast votes, contribute to the treasury, or send tokens. Their existing token balance is preserved, but they are excluded from governance participation until reactivated by the contract owner.

**Quorum Denominator Risk**
If total token supply is zero (no tenants registered), the quorum threshold is zero, which means any proposal technically meets quorum. Deploy with at least one registered tenant before allowing proposals to be created.

**No Upgradeability**
Clarity contracts are immutable after deployment. All logic and parameters are fixed at deploy time. Budget, voting period, quorum, and approval thresholds cannot be changed without redeploying a new contract.

**Audit Recommendation**
Before mainnet deployment, engage a qualified Clarity smart contract auditor to review the contract for edge cases, particularly around token transfer interactions, treasury arithmetic, and voting weight capture semantics.

---

## License

This project is provided under the ISC License. See the `package.json` for details.
