# TreasuryMesh

**Version:** 1.0.0

TreasuryMesh enables transparent on-chain allocation of DAO funds across grants, investments, and operating budgets. Built on the Stacks blockchain using the Clarity smart contract language, TreasuryMesh provides DAOs with a complete treasury management system featuring categorized budget allocations, proposal-based disbursements with on-chain voting, and full spending transparency.

---

## Table of Contents

- [Features](#features)
- [Architecture Overview](#architecture-overview)
- [Constants and Configuration](#constants-and-configuration)
- [Contract Functions](#contract-functions)
  - [Admin Functions](#admin-functions)
  - [Treasury Deposit Functions](#treasury-deposit-functions)
  - [Proposal and Voting Functions](#proposal-and-voting-functions)
  - [Read-Only Functions](#read-only-functions)
- [Error Codes](#error-codes)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Features

- **Categorized Budget Allocation** -- Treasury funds are organized into three categories: Grants, Investments, and Operations. The contract owner can allocate and reallocate funds across categories as needed.
- **Open Deposits** -- Any principal can deposit STX into the treasury. Deposited funds are initially held as unallocated and must be explicitly assigned to a budget category by the owner.
- **Membership-Gated Governance** -- Only active DAO members can create spending proposals and vote. Membership is managed by the contract owner.
- **Proposal-Based Disbursements** -- Members propose spending from a specific budget category. Each proposal includes a recipient, amount, category, title, and description.
- **On-Chain Voting** -- Members cast a single vote (for or against) on each proposal. Double voting is prevented at the contract level.
- **Quorum and Approval Thresholds** -- Proposals require at least 30% member participation (quorum) and 60% approval among voters to pass.
- **Automatic Execution** -- Approved proposals are executed on-chain during finalization, transferring STX directly to the recipient.
- **Full Transparency** -- All balances, allocations, proposals, votes, and disbursement totals are queryable through read-only functions.

---

## Architecture Overview

```
Depositors (any principal)
        |
        v
   [ deposit() ]
        |
        v
+-------------------+
|  Unallocated Pool  |
+-------------------+
        |
   [ allocate-budget() ]  (owner only)
        |
        v
+----------+  +-------------+  +------------+
|  Grants  |  | Investments |  | Operations |
+----------+  +-------------+  +------------+
        \          |           /
    [ create-proposal() ]  (members only)
              |
         [ vote() ]  (members only)
              |
    [ finalize-proposal() ]
              |
         (if approved)
              |
              v
        STX Transfer --> Recipient
```

---

## Constants and Configuration

### Allocation Categories

| Constant               | Value | Description                          |
|------------------------|-------|--------------------------------------|
| `CATEGORY_GRANTS`      | `u1`  | Funds earmarked for grant programs   |
| `CATEGORY_INVESTMENTS` | `u2`  | Funds earmarked for investments      |
| `CATEGORY_OPERATIONS`  | `u3`  | Funds earmarked for operating costs  |

### Proposal Statuses

| Constant          | Value | Description                        |
|-------------------|-------|------------------------------------|
| `STATUS_PENDING`  | `u0`  | Proposal is open for voting        |
| `STATUS_APPROVED` | `u1`  | Proposal was approved (unused directly; see EXECUTED) |
| `STATUS_REJECTED` | `u2`  | Proposal was rejected by voters    |
| `STATUS_EXECUTED` | `u3`  | Proposal was approved and funds transferred |

### Governance Thresholds

| Parameter             | Value | Description                                  |
|-----------------------|-------|----------------------------------------------|
| `APPROVAL_THRESHOLD`  | `u60` | 60% of votes must be in favor for approval   |
| `QUORUM_THRESHOLD`    | `u30` | 30% of active members must vote to finalize  |

---

## Contract Functions

### Admin Functions

#### `add-member`

Adds a new member to the DAO. Only callable by the contract owner.

| Parameter    | Type        | Description                        |
|-------------|-------------|------------------------------------|
| `new-member` | `principal` | The address to add as a DAO member |

**Returns:** `(response bool uint)` -- `(ok true)` on success.

**Authorization:** Contract owner only.

---

#### `remove-member`

Deactivates an existing member. The member record is retained but marked inactive. Only callable by the contract owner.

| Parameter | Type        | Description                           |
|----------|-------------|---------------------------------------|
| `member`  | `principal` | The address of the member to remove   |

**Returns:** `(response bool uint)` -- `(ok true)` on success.

**Authorization:** Contract owner only.

---

### Treasury Deposit Functions

#### `deposit`

Deposits STX into the treasury. Callable by any principal. Deposited funds are added to the unallocated balance.

| Parameter | Type   | Description                        |
|----------|--------|------------------------------------|
| `amount`  | `uint` | The amount of STX (in microSTX) to deposit |

**Returns:** `(response uint uint)` -- `(ok amount)` on success.

**Authorization:** Open to all.

---

#### `allocate-budget`

Moves funds from the unallocated pool into a specific budget category. Only callable by the contract owner.

| Parameter  | Type   | Description                                |
|-----------|--------|--------------------------------------------|
| `category` | `uint` | The target category (`u1`, `u2`, or `u3`)  |
| `amount`   | `uint` | The amount of STX to allocate              |

**Returns:** `(response uint uint)` -- `(ok amount)` on success.

**Authorization:** Contract owner only.

---

#### `reallocate-budget`

Moves funds from one budget category to another. Only callable by the contract owner.

| Parameter       | Type   | Description                                |
|----------------|--------|--------------------------------------------|
| `from-category` | `uint` | The source category                        |
| `to-category`   | `uint` | The destination category                   |
| `amount`        | `uint` | The amount of STX to reallocate            |

**Returns:** `(response uint uint)` -- `(ok amount)` on success.

**Authorization:** Contract owner only.

---

### Proposal and Voting Functions

#### `create-proposal`

Creates a new spending proposal targeting a specific budget category. The requested amount must not exceed the current category budget.

| Parameter     | Type                  | Description                                 |
|--------------|-----------------------|---------------------------------------------|
| `recipient`   | `principal`           | The address that will receive the funds      |
| `amount`      | `uint`                | The amount of STX requested                  |
| `category`    | `uint`                | The budget category to draw from             |
| `title`       | `(string-ascii 80)`   | A short title for the proposal               |
| `description` | `(string-ascii 256)`  | A longer description of the proposal purpose |

**Returns:** `(response uint uint)` -- `(ok proposal-id)` with the new proposal's ID.

**Authorization:** Active DAO members only.

---

#### `vote`

Casts a vote on a pending proposal. Each member may vote once per proposal.

| Parameter     | Type   | Description                                      |
|--------------|--------|--------------------------------------------------|
| `proposal-id` | `uint` | The ID of the proposal to vote on                |
| `in-favor`    | `bool` | `true` to vote in favor, `false` to vote against |

**Returns:** `(response bool uint)` -- `(ok true)` on success.

**Authorization:** Active DAO members only. One vote per member per proposal.

---

#### `finalize-proposal`

Finalizes a pending proposal by checking quorum and approval thresholds. If approved, the STX transfer is executed immediately. If rejected, the proposal is marked accordingly. Any active member can call this function.

| Parameter     | Type   | Description                        |
|--------------|--------|------------------------------------|
| `proposal-id` | `uint` | The ID of the proposal to finalize |

**Returns:** `(response uint uint)` -- `(ok STATUS_EXECUTED)` if approved and transferred, `(ok STATUS_REJECTED)` if not approved.

**Authorization:** Active DAO members only. Requires quorum (30% participation).

---

### Read-Only Functions

#### `get-treasury-summary`

Returns a complete overview of the treasury state.

**Parameters:** None.

**Returns:** A tuple containing:
- `total-treasury` -- Total STX held in the contract
- `unallocated` -- STX not yet assigned to any category
- `grants-budget` -- Current grants category balance
- `investments-budget` -- Current investments category balance
- `operations-budget` -- Current operations category balance
- `total-disbursed` -- Total STX disbursed across all time
- `member-count` -- Number of active DAO members
- `proposal-count` -- Total number of proposals created

---

#### `get-budget`

Returns the current budget balance for a specific category.

| Parameter  | Type   | Description        |
|-----------|--------|--------------------|
| `category` | `uint` | The category ID    |

**Returns:** `(response uint)` -- The budget balance.

---

#### `get-category-disbursed`

Returns the total amount disbursed from a specific category.

| Parameter  | Type   | Description        |
|-----------|--------|--------------------|
| `category` | `uint` | The category ID    |

**Returns:** `(response uint)` -- The total disbursed amount.

---

#### `get-proposal`

Returns the full details of a proposal.

| Parameter     | Type   | Description        |
|--------------|--------|--------------------|
| `proposal-id` | `uint` | The proposal ID    |

**Returns:** `(optional ...)` -- The proposal tuple, or `none` if not found.

---

#### `get-vote`

Checks whether a principal has voted on a given proposal, and how they voted.

| Parameter     | Type        | Description            |
|--------------|-------------|------------------------|
| `proposal-id` | `uint`      | The proposal ID        |
| `voter`       | `principal` | The voter's address    |

**Returns:** `(optional { in-favor: bool })` -- The vote record, or `none` if the principal has not voted.

---

#### `get-member-info`

Returns membership details for a given principal.

| Parameter | Type        | Description              |
|----------|-------------|--------------------------|
| `account` | `principal` | The principal to look up |

**Returns:** `(optional { joined-at: uint, is-active: bool })` -- The member record, or `none`.

---

#### `get-member-count`

Returns the current number of active DAO members.

**Parameters:** None.

**Returns:** `uint`

---

#### `get-proposal-count`

Returns the total number of proposals created.

**Parameters:** None.

**Returns:** `uint`

---

## Error Codes

| Code   | Constant                 | Description                                        |
|--------|--------------------------|----------------------------------------------------|
| `u1000` | `ERR_UNAUTHORIZED`      | Caller is not authorized for this action           |
| `u1001` | `ERR_INVALID_AMOUNT`    | Amount must be greater than zero                   |
| `u1002` | `ERR_INVALID_CATEGORY`  | Category ID is not one of `u1`, `u2`, or `u3`     |
| `u1003` | `ERR_INSUFFICIENT_BUDGET` | Category or unallocated balance is too low        |
| `u1004` | `ERR_PROPOSAL_NOT_FOUND` | No proposal exists with the given ID              |
| `u1005` | `ERR_ALREADY_VOTED`     | Caller has already voted on this proposal          |
| `u1006` | `ERR_PROPOSAL_NOT_PENDING` | Proposal has already been finalized              |
| `u1007` | `ERR_QUORUM_NOT_MET`    | Not enough members have voted to reach quorum      |
| `u1008` | `ERR_NOT_A_MEMBER`      | Caller is not an active DAO member                 |
| `u1009` | `ERR_ALREADY_MEMBER`    | Principal is already an active member              |
| `u1010` | `ERR_TRANSFER_FAILED`   | The STX transfer failed                            |
| `u1011` | `ERR_INVALID_RECIPIENT` | Recipient cannot be the contract itself            |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Node.js](https://nodejs.org/) (v18+ recommended, for running integration tests)
- A Stacks wallet for deployment (e.g., [Hiro Wallet](https://wallet.hiro.so/))

### Project Setup

1. Install Clarinet if you have not already:

```bash
brew install hirosystems/formulas/clarinet
```

Or follow the [official installation guide](https://docs.hiro.so/clarinet/getting-started).

2. Create a new Clarinet project:

```bash
clarinet new treasury-mesh
cd treasury-mesh
```

3. Add the TreasuryMesh contract to the project:

```bash
cp path/to/treasury-mesh.clar contracts/treasury-mesh.clar
```

4. Register the contract in `Clarinet.toml` if it is not auto-detected:

```toml
[contracts.treasury-mesh]
path = "contracts/treasury-mesh.clar"
clarity_version = 2
epoch = 2.5
```

5. Verify the contract compiles:

```bash
clarinet check
```

---

## Testing

### Using the Clarinet Console

Launch the interactive REPL to test functions manually:

```bash
clarinet console
```

Example session:

```clarity
;; Deposit 1,000,000 microSTX into the treasury
(contract-call? .treasury-mesh deposit u1000000)

;; Allocate 500,000 to grants
(contract-call? .treasury-mesh allocate-budget u1 u500000)

;; Add a member
(contract-call? .treasury-mesh add-member 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; View treasury summary
(contract-call? .treasury-mesh get-treasury-summary)
```

### Unit Tests

Create unit tests in the `tests/` directory using the Clarinet test framework:

```bash
clarinet test
```

---

## Deployment

### Deploying to Devnet

1. Start the local devnet environment:

```bash
clarinet devnet start
```

2. The contract will be automatically deployed based on your `Clarinet.toml` and deployment plan configuration.

### Deploying to Testnet

1. Configure your deployment plan in `deployments/default.testnet-plan.yaml` with your deployer address and STX fee.

2. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

4. Confirm the deployment transaction using a block explorer such as [Hiro Explorer](https://explorer.hiro.so/?chain=testnet).

### Deploying to Mainnet

1. Generate the mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

2. Review the plan carefully in `deployments/default.mainnet-plan.yaml`. Verify the deployer address, contract name, and estimated fees.

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

4. Verify the deployment on the [Hiro Explorer](https://explorer.hiro.so/).

**Important:** The deployer address becomes the `CONTRACT_OWNER` and has permanent admin privileges. Use a secure, dedicated wallet for mainnet deployment.

---

## Usage Examples

### End-to-End Workflow

1. **Deploy the contract** to your target network.

2. **Deposit funds** into the treasury:
   ```clarity
   (contract-call? .treasury-mesh deposit u10000000)
   ```

3. **Allocate budgets** across categories:
   ```clarity
   (contract-call? .treasury-mesh allocate-budget u1 u4000000) ;; Grants
   (contract-call? .treasury-mesh allocate-budget u2 u3000000) ;; Investments
   (contract-call? .treasury-mesh allocate-budget u3 u3000000) ;; Operations
   ```

4. **Add DAO members** who will govern spending:
   ```clarity
   (contract-call? .treasury-mesh add-member 'ST1MEMBER1...)
   (contract-call? .treasury-mesh add-member 'ST2MEMBER2...)
   ```

5. **A member creates a proposal** to disburse funds:
   ```clarity
   (contract-call? .treasury-mesh create-proposal
     'ST1RECIPIENT...
     u500000
     u1
     "Community Dev Grant Q1"
     "Fund community developer for Q1 deliverables"
   )
   ```

6. **Members vote** on the proposal:
   ```clarity
   (contract-call? .treasury-mesh vote u1 true)  ;; vote in favor
   (contract-call? .treasury-mesh vote u1 false) ;; vote against
   ```

7. **Finalize the proposal** once enough votes are cast:
   ```clarity
   (contract-call? .treasury-mesh finalize-proposal u1)
   ```

8. **Query the treasury** to verify the state:
   ```clarity
   (contract-call? .treasury-mesh get-treasury-summary)
   (contract-call? .treasury-mesh get-proposal u1)
   ```

---

## Security Considerations

- **Owner Privilege:** The `CONTRACT_OWNER` is set to `tx-sender` at deployment time and cannot be changed. The owner has exclusive control over membership and budget allocation. Protect the deployer wallet accordingly.
- **No Time Locks:** Proposals do not have an expiration window. A proposal can remain in the pending state indefinitely and be finalized at any time once quorum is met.
- **Integer Arithmetic:** Percentage calculations use integer division, which truncates. Boundary-case vote ratios (e.g., exactly 60% with rounding) should be tested thoroughly.
- **No Delegation:** Voting power cannot be delegated. Each member has exactly one vote per proposal.
- **Recipient Validation:** The contract prevents sending funds to itself, but does not validate whether the recipient is a smart contract or standard principal.
- **Audit Recommendation:** This contract has not been independently audited. A professional security audit is recommended before deploying to mainnet with significant treasury funds.

---

## License

This project is open source. See the LICENSE file for details.