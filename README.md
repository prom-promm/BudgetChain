# BudgetChain

Participatory budgeting protocol for community spending priorities and transparent treasury management, built on the Stacks blockchain using the Clarity smart contract language.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Overview

BudgetChain enables communities to collectively govern a shared on-chain treasury through a structured proposal-and-vote lifecycle. Token-holders (members) submit spending proposals, cast weighted votes, and the contract autonomously enforces quorum and approval thresholds before any funds are disbursed. Every deposit, vote, and execution is recorded immutably on Stacks, providing full financial transparency with no trusted intermediary.

The contract follows a strict four-phase lifecycle for every spending proposal:

```
Submit --> Vote --> Finalize --> Execute
```

---

## Features

- **Community Treasury**: Any principal can deposit STX into the shared treasury. All balances and deposit history are stored on-chain and publicly readable.
- **Weighted Governance**: Members hold numeric voting power assigned by the contract owner, enabling token-weighted or role-weighted participation models.
- **Spending Proposals**: Registered members can propose arbitrary STX disbursements with a title, description, recipient address, and amount, all bounded by the current treasury balance.
- **Time-Bounded Voting**: Each proposal has a configurable voting window (default: 144 blocks, approximately one day). Votes cannot be cast after the window closes.
- **Quorum Enforcement**: A minimum percentage of total voting power must participate before a proposal outcome is considered legitimate (default: 20%).
- **Approval Threshold**: Among the votes cast, a configurable percentage must be in favor for a proposal to pass (default: 51%, simple majority).
- **Permissioned Execution**: Any caller can trigger execution of a passed proposal, which transfers the specified STX amount directly to the recipient from the contract.
- **Double-Vote Prevention**: The contract records each (voter, proposal) pair and rejects any subsequent vote from the same member on the same proposal.
- **Deposit Audit Log**: Every treasury deposit is logged with the depositor address, amount, and block height, creating a complete immutable financial trail.
- **Configurable Governance Parameters**: The contract owner can update the voting period, quorum percentage, and approval threshold at any time without redeploying.
- **Read-Only Query Surface**: A comprehensive set of read-only functions exposes all contract state to off-chain clients without requiring a transaction.

---

## Technical Specifications

| Property              | Value                                              |
|-----------------------|----------------------------------------------------|
| Blockchain            | Stacks                                             |
| Smart Contract Language | Clarity 3                                        |
| Epoch                 | Latest                                             |
| Development Framework | Clarinet                                           |
| Test Framework        | Vitest with clarinet-js-sdk                        |
| SDK                   | @hirosystems/clarinet-sdk ^3.6.0                   |
| Stacks Transactions   | @stacks/transactions ^7.2.0                        |
| Contract Name         | BudgetChain                                        |
| Contract File         | BudgetChain_contract/contracts/BudgetChain.clar    |
| Native Token          | STX (microSTX units)                               |

### Governance Defaults

| Parameter         | Default Value | Description                                           |
|-------------------|---------------|-------------------------------------------------------|
| `voting-period`   | 144 blocks    | Approximately 1 day at 10-minute average block times  |
| `quorum-pct`      | 20%           | Minimum share of total voting power that must vote    |
| `threshold-pct`   | 51%           | Minimum share of cast votes that must be in favor     |

### Proposal Lifecycle States

| Constant         | Value | Description                                       |
|------------------|-------|---------------------------------------------------|
| `STATUS-ACTIVE`  | 1     | Voting window is open or pending finalization     |
| `STATUS-PASSED`  | 2     | Quorum and threshold met; awaiting execution      |
| `STATUS-REJECTED`| 3     | Quorum or threshold not met; proposal is closed   |
| `STATUS-EXECUTED`| 4     | Funds have been transferred to the recipient      |

### Error Codes

| Constant                   | Code  | Trigger Condition                                      |
|----------------------------|-------|--------------------------------------------------------|
| `ERR-NOT-AUTHORIZED`       | u100  | Caller is not the contract owner                       |
| `ERR-ALREADY-MEMBER`       | u101  | Address is already a registered member                 |
| `ERR-NOT-MEMBER`           | u102  | Address is not a registered member                     |
| `ERR-PROPOSAL-NOT-FOUND`   | u103  | No proposal exists with the given ID                   |
| `ERR-VOTING-CLOSED`        | u104  | Voting window has ended or status is not ACTIVE        |
| `ERR-VOTING-OPEN`          | u105  | Attempt to finalize before voting window closes        |
| `ERR-ALREADY-VOTED`        | u106  | Member has already voted on this proposal              |
| `ERR-INSUFFICIENT-FUNDS`   | u107  | Requested amount exceeds treasury balance              |
| `ERR-PROPOSAL-EXECUTED`    | u108  | Proposal has already been executed                     |
| `ERR-PROPOSAL-REJECTED`    | u109  | Proposal was rejected and cannot be executed           |
| `ERR-INVALID-AMOUNT`       | u110  | Amount is zero, negative, or out of a valid range      |
| `ERR-INVALID-DURATION`     | u111  | Voting period duration is zero                         |
| `ERR-QUORUM-NOT-MET`       | u112  | Insufficient participation to reach quorum             |
| `ERR-THRESHOLD-NOT-MET`    | u113  | Insufficient approval votes to meet threshold          |
| `ERR-ZERO-VOTING-POWER`    | u114  | Member's voting power is zero                          |
| `ERR-DEPOSIT-FAILED`       | u115  | STX transfer to contract failed                        |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://docs.hiro.so/clarinet/getting-started) v2 or later
- [Git](https://git-scm.com/)

### Clone the Repository

```bash
git clone <repository-url>
cd BudgetChain
```

### Install JavaScript Dependencies

```bash
cd BudgetChain_contract
npm install
```

### Verify Clarinet Setup

```bash
clarinet check
```

This command parses and type-checks all Clarity contracts. A clean output with no errors confirms the environment is correctly configured.

### Run Tests

```bash
npm test
```

To run tests with coverage and cost reporting:

```bash
npm run test:report
```

To run tests in watch mode (re-runs on any contract or test file change):

```bash
npm run test:watch
```

---

## Usage Examples

All examples use the Clarinet console (`clarinet console` from inside `BudgetChain_contract/`) or the `@stacks/transactions` SDK. STX amounts are expressed in microSTX (1 STX = 1,000,000 microSTX).

### Fund the Treasury

Any principal can deposit STX into the shared treasury:

```clarity
;; Deposit 100 STX (100,000,000 microSTX)
(contract-call? .BudgetChain deposit u100000000)
```

### Register a Community Member

Only the contract owner can add members and assign their voting power:

```clarity
;; Add wallet_1 as a member with voting power of 100
(contract-call? .BudgetChain add-member 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5 u100)

;; Update an existing member's voting power
(contract-call? .BudgetChain update-voting-power 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5 u150)

;; Remove a member
(contract-call? .BudgetChain remove-member 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
```

### Submit a Spending Proposal

Any registered member can submit a proposal:

```clarity
;; Propose transferring 10 STX to a recipient for a community initiative
(contract-call? .BudgetChain submit-proposal
  "Community Garden Fund"
  "Allocate funds for seeds and tools for the Q1 community garden project."
  u10000000
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)
```

The function returns `(ok proposal-id)` on success. The returned ID is used in all subsequent vote and execution calls.

### Cast a Vote

Any registered member can vote on an active proposal:

```clarity
;; Vote in favor of proposal 0
(contract-call? .BudgetChain cast-vote u0 true)

;; Vote against proposal 0
(contract-call? .BudgetChain cast-vote u0 false)
```

### Finalize a Proposal

After the voting window closes, anyone can finalize the proposal to record its outcome:

```clarity
;; Finalize proposal 0 (callable only after end-block)
(contract-call? .BudgetChain finalize-proposal u0)
```

Returns `(ok u2)` if the proposal passed, `(ok u3)` if rejected.

### Execute a Passed Proposal

After finalization, anyone can trigger execution to disburse the funds:

```clarity
;; Execute proposal 0
(contract-call? .BudgetChain execute-proposal u0)
```

Returns `(ok amount)` on success, where `amount` is the STX transferred.

### Query Contract State

```clarity
;; Get treasury balance
(contract-call? .BudgetChain get-treasury-balance)

;; Get full proposal details
(contract-call? .BudgetChain get-proposal u0)

;; Get number of proposals
(contract-call? .BudgetChain get-proposal-count)

;; Get member info
(contract-call? .BudgetChain get-member 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)

;; Get total voting power across all members
(contract-call? .BudgetChain get-total-voting-power)

;; Get a specific vote record
(contract-call? .BudgetChain get-vote 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5 u0)

;; Get current governance parameters
(contract-call? .BudgetChain get-governance-params)

;; Check if voting is still open on a proposal
(contract-call? .BudgetChain is-voting-open u0)

;; Get a deposit log entry by index
(contract-call? .BudgetChain get-deposit u0)

;; Get total deposit count
(contract-call? .BudgetChain get-deposit-count)
```

### Update Governance Parameters (Owner Only)

```clarity
;; Change voting period to 288 blocks (~2 days)
(contract-call? .BudgetChain set-voting-period u288)

;; Require 30% quorum
(contract-call? .BudgetChain set-quorum-pct u30)

;; Require 66% approval (supermajority)
(contract-call? .BudgetChain set-threshold-pct u66)
```

---

## Contract Functions Documentation

### Governance Setters (Owner Only)

#### `set-voting-period`

```clarity
(define-public (set-voting-period (blocks uint)) ...)
```

Sets the number of blocks a proposal remains open for voting. Must be greater than zero. Returns `(ok blocks)`.

#### `set-quorum-pct`

```clarity
(define-public (set-quorum-pct (pct uint)) ...)
```

Sets the minimum percentage of total voting power that must participate for a vote to be valid. Must be between 1 and 100 inclusive. Returns `(ok pct)`.

#### `set-threshold-pct`

```clarity
(define-public (set-threshold-pct (pct uint)) ...)
```

Sets the minimum percentage of cast votes that must be in favor for a proposal to pass. Must be between 1 and 100 inclusive. Returns `(ok pct)`.

---

### Membership Management (Owner Only)

#### `add-member`

```clarity
(define-public (add-member (addr principal) (power uint)) ...)
```

Registers a new community member with the given voting power. `power` must be greater than zero. Increments `total-voting-power`. Returns `(ok power)`.

#### `update-voting-power`

```clarity
(define-public (update-voting-power (addr principal) (new-power uint)) ...)
```

Updates an existing member's voting power. Adjusts `total-voting-power` accordingly. `new-power` must be greater than zero. Returns `(ok new-power)`.

#### `remove-member`

```clarity
(define-public (remove-member (addr principal)) ...)
```

Removes a member from the registry and deducts their power from `total-voting-power`. Returns `(ok power)` where `power` is the removed member's former voting power.

---

### Treasury

#### `deposit`

```clarity
(define-public (deposit (amount uint)) ...)
```

Transfers `amount` microSTX from the caller to the contract, increments `treasury-balance`, and appends a record to `deposit-log`. Open to any principal. Returns `(ok amount)`.

---

### Proposals

#### `submit-proposal`

```clarity
(define-public (submit-proposal
    (title       (string-ascii 64))
    (description (string-ascii 256))
    (amount      uint)
    (recipient   principal)) ...)
```

Creates a new spending proposal. Restricted to registered members. The requested `amount` must not exceed `treasury-balance`. Returns `(ok proposal-id)`.

---

### Voting

#### `cast-vote`

```clarity
(define-public (cast-vote (proposal-id uint) (support bool)) ...)
```

Records a vote on an active proposal. `support = true` adds the caller's voting power to `votes-for`; `support = false` adds it to `votes-against`. Each member may vote at most once per proposal. Returns `(ok power)`.

---

### Finalization and Execution

#### `finalize-proposal`

```clarity
(define-public (finalize-proposal (proposal-id uint)) ...)
```

Evaluates a proposal after its voting window has closed. Checks whether total participation meets `quorum-pct` and whether votes in favor meet `threshold-pct`. Updates the proposal status to `STATUS-PASSED` or `STATUS-REJECTED`. Returns `(ok status)`.

#### `execute-proposal`

```clarity
(define-public (execute-proposal (proposal-id uint)) ...)
```

Disburses the approved amount to the proposal's `recipient` via an `as-contract stx-transfer?`. Updates `treasury-balance` and sets the proposal status to `STATUS-EXECUTED`. Open to any caller once the proposal has `STATUS-PASSED`. Returns `(ok amount)`.

---

### Read-Only Functions

| Function                              | Returns                                         |
|---------------------------------------|-------------------------------------------------|
| `get-treasury-balance`                | `(ok uint)` current treasury balance            |
| `get-proposal (id uint)`              | `(ok (optional proposal-tuple))`                |
| `get-proposal-count`                  | `(ok uint)` total proposals ever submitted      |
| `get-member (addr principal)`         | `(ok (optional member-tuple))`                  |
| `get-total-voting-power`              | `(ok uint)` sum of all member voting powers     |
| `get-vote (voter principal) (id uint)`| `(ok (optional vote-tuple))`                    |
| `get-governance-params`               | `(ok { voting-period, quorum-pct, threshold-pct })` |
| `get-deposit (index uint)`            | `(ok (optional deposit-tuple))`                 |
| `get-deposit-count`                   | `(ok uint)` total number of deposit entries     |
| `is-voting-open (proposal-id uint)`   | `(ok bool)` whether voting window is active     |

---

## Deployment Guide

### Local Development Network (Devnet)

1. Navigate to the contract project directory:

   ```bash
   cd BudgetChain_contract
   ```

2. Start the local Devnet (requires Docker):

   ```bash
   clarinet integrate
   ```

   Clarinet spins up a local Stacks node and deploys all contracts defined in `Clarinet.toml` automatically.

3. Open the Clarinet console to interact with the deployed contract:

   ```bash
   clarinet console
   ```

### Testnet Deployment

1. Configure `BudgetChain_contract/settings/Testnet.toml` with your deployer address and network settings.

2. Deploy using the Clarinet CLI:

   ```bash
   clarinet deployments apply --testnet --no-dashboard
   ```

   Alternatively, build a deployment plan first for review:

   ```bash
   clarinet deployments generate --testnet
   ```

3. Confirm the contract is live by querying the Hiro API:

   ```
   https://api.testnet.hiro.so/v2/contracts/interface/<deployer-address>.BudgetChain
   ```

### Mainnet Deployment

1. Ensure your Stacks wallet has sufficient STX for deployment fees.

2. Configure `BudgetChain_contract/settings/Mainnet.toml` with your mainnet deployer address.

3. Apply the mainnet deployment:

   ```bash
   clarinet deployments apply --mainnet --no-dashboard
   ```

4. After deployment, verify the contract is indexed at:

   ```
   https://api.hiro.so/v2/contracts/interface/<deployer-address>.BudgetChain
   ```

5. Record the deployed contract principal and distribute it to community members.

### Post-Deployment Setup Checklist

After the contract is deployed, the contract owner (deployer) should perform the following steps in order:

- [ ] Deposit initial STX into the treasury via `deposit`
- [ ] Add founding community members via `add-member` with appropriate voting powers
- [ ] Optionally adjust governance parameters (`set-voting-period`, `set-quorum-pct`, `set-threshold-pct`) before any proposals are created
- [ ] Publish the contract address and ABI to community members

---

## Security Notes

### Access Control

- **Owner Privilege**: The `CONTRACT-OWNER` constant is bound at deployment time to `tx-sender`. This address permanently controls membership management and governance parameter updates. There is no ownership transfer function; the deployer address is the owner for the lifetime of the contract. Secure the deployer private key accordingly.
- **Member Actions**: Depositing, submitting proposals, and voting are all restricted to registered members (except deposits, which are open to any principal). The owner must explicitly grant membership.

### Treasury Custody

- The contract holds STX via `as-contract tx-sender`. Funds can only leave the contract through `execute-proposal`, which requires an on-chain governance decision. There is no owner-controlled withdrawal backdoor.
- Proposal amounts are validated against the live treasury balance at submission time and again at execution time. A double-spend between submission and execution is not possible because each execution deducts the balance before updating state.

### Integer Arithmetic

- All arithmetic uses unsigned integers (`uint`). The quorum and threshold checks use the expression `numerator * 100 >= denominator * pct` to avoid floating-point division and stay within Clarity's integer model. Division by zero is explicitly guarded.

### Reentrancy

- Clarity does not support dynamic dispatch or external contract calls that could re-enter this contract. The STX transfer in `execute-proposal` uses `as-contract stx-transfer?`, which is atomic. State is updated after the transfer completes.

### Proposal Finality

- Once a proposal reaches `STATUS-REJECTED` or `STATUS-EXECUTED`, its status cannot change. The contract enforces this in both `finalize-proposal` (only operates on `STATUS-ACTIVE`) and `execute-proposal` (only operates on `STATUS-PASSED`).
- There is no mechanism to cancel an active proposal. Community members should review proposals carefully before the voting window opens.

### Voting Power and Quorum Gaming

- Because the owner can update voting power at any time, changes to member weights after proposals are created but before they are finalized will affect the `total-voting-power` denominator used in quorum calculations. In a production deployment it is recommended to freeze membership changes during active voting windows through a social or procedural convention.
- Total voting power is tracked as a running sum and is updated atomically on each `add-member`, `update-voting-power`, and `remove-member` call.

### Audit and Transparency

- All deposits are permanently recorded in `deposit-log` with depositor, amount, and block height.
- All votes are permanently recorded in `votes-cast` with voter, proposal ID, support direction, and voting power at time of vote.
- All proposal state transitions are visible on-chain and queryable via the read-only function surface.
