;; title: TreasuryMesh
;; version: 1.0.0
;; summary: Transparent on-chain DAO treasury allocation across grants, investments, and operating budgets
;; description: TreasuryMesh enables DAOs to deposit STX into a shared treasury, create
;;   categorized budget allocations (grants, investments, operations), propose and vote
;;   on disbursements, and track all spending transparently on-chain.

;; =============================================
;; Constants
;; =============================================

;; Contract deployer is the initial admin
(define-constant CONTRACT_OWNER tx-sender)

;; Allocation categories
(define-constant CATEGORY_GRANTS u1)
(define-constant CATEGORY_INVESTMENTS u2)
(define-constant CATEGORY_OPERATIONS u3)

;; Proposal statuses
(define-constant STATUS_PENDING u0)
(define-constant STATUS_APPROVED u1)
(define-constant STATUS_REJECTED u2)
(define-constant STATUS_EXECUTED u3)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u1000))
(define-constant ERR_INVALID_AMOUNT (err u1001))
(define-constant ERR_INVALID_CATEGORY (err u1002))
(define-constant ERR_INSUFFICIENT_BUDGET (err u1003))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u1004))
(define-constant ERR_ALREADY_VOTED (err u1005))
(define-constant ERR_PROPOSAL_NOT_PENDING (err u1006))
(define-constant ERR_QUORUM_NOT_MET (err u1007))
(define-constant ERR_NOT_A_MEMBER (err u1008))
(define-constant ERR_ALREADY_MEMBER (err u1009))
(define-constant ERR_TRANSFER_FAILED (err u1010))
(define-constant ERR_INVALID_RECIPIENT (err u1011))

;; Governance thresholds
(define-constant APPROVAL_THRESHOLD u60) ;; 60% approval needed
(define-constant QUORUM_THRESHOLD u30)   ;; 30% of members must vote

;; =============================================
;; Data Variables
;; =============================================

;; Treasury balance tracking per category
(define-data-var grants-budget uint u0)
(define-data-var investments-budget uint u0)
(define-data-var operations-budget uint u0)

;; Total treasury balance (sum of all categories + unallocated)
(define-data-var total-treasury uint u0)
(define-data-var unallocated-balance uint u0)

;; Proposal counter
(define-data-var proposal-counter uint u0)

;; Member counter
(define-data-var member-count uint u0)

;; Total disbursed tracking
(define-data-var total-disbursed uint u0)

;; =============================================
;; Data Maps
;; =============================================

;; DAO membership -- members can vote on proposals
(define-map members
  principal
  {
    joined-at: uint,
    is-active: bool
  }
)

;; Spending proposals
(define-map proposals
  uint ;; proposal-id
  {
    proposer: principal,
    recipient: principal,
    amount: uint,
    category: uint,
    title: (string-ascii 80),
    description: (string-ascii 256),
    status: uint,
    votes-for: uint,
    votes-against: uint,
    total-votes: uint,
    created-at: uint
  }
)

;; Vote tracking -- prevents double voting
(define-map votes
  { proposal-id: uint, voter: principal }
  { in-favor: bool }
)

;; Per-category disbursement history counters
(define-map category-disbursed
  uint ;; category
  uint ;; total disbursed from this category
)

;; =============================================
;; Private Functions
;; =============================================

;; Validate that a category ID is valid
(define-private (is-valid-category (category uint))
  (or (is-eq category CATEGORY_GRANTS)
      (is-eq category CATEGORY_INVESTMENTS)
      (is-eq category CATEGORY_OPERATIONS))
)

;; Check if caller is a DAO member
(define-private (is-member (account principal))
  (match (map-get? members account)
    member (get is-active member)
    false
  )
)

;; Check if caller is the contract owner
(define-private (is-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; Get the budget for a given category
(define-private (get-category-budget (category uint))
  (if (is-eq category CATEGORY_GRANTS)
    (var-get grants-budget)
    (if (is-eq category CATEGORY_INVESTMENTS)
      (var-get investments-budget)
      (if (is-eq category CATEGORY_OPERATIONS)
        (var-get operations-budget)
        u0
      )
    )
  )
)

;; Decrease budget for a category
(define-private (decrease-category-budget (category uint) (amount uint))
  (if (is-eq category CATEGORY_GRANTS)
    (var-set grants-budget (- (var-get grants-budget) amount))
    (if (is-eq category CATEGORY_INVESTMENTS)
      (var-set investments-budget (- (var-get investments-budget) amount))
      (if (is-eq category CATEGORY_OPERATIONS)
        (var-set operations-budget (- (var-get operations-budget) amount))
        false
      )
    )
  )
)

;; Increase budget for a category
(define-private (increase-category-budget (category uint) (amount uint))
  (if (is-eq category CATEGORY_GRANTS)
    (var-set grants-budget (+ (var-get grants-budget) amount))
    (if (is-eq category CATEGORY_INVESTMENTS)
      (var-set investments-budget (+ (var-get investments-budget) amount))
      (if (is-eq category CATEGORY_OPERATIONS)
        (var-set operations-budget (+ (var-get operations-budget) amount))
        false
      )
    )
  )
)

;; =============================================
;; Public Functions -- Admin / Setup
;; =============================================

;; Add a new member to the DAO (owner only)
(define-public (add-member (new-member principal))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (not (is-member new-member)) ERR_ALREADY_MEMBER)
    (map-set members new-member { joined-at: stacks-block-height, is-active: true })
    (var-set member-count (+ (var-get member-count) u1))
    (ok true)
  )
)

;; Remove a member from the DAO (owner only)
(define-public (remove-member (member principal))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (is-member member) ERR_NOT_A_MEMBER)
    (map-set members member
      (merge (unwrap-panic (map-get? members member)) { is-active: false })
    )
    (var-set member-count (- (var-get member-count) u1))
    (ok true)
  )
)

;; =============================================
;; Public Functions -- Treasury Deposits
;; =============================================

;; Deposit STX into the treasury (anyone can deposit)
(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set total-treasury (+ (var-get total-treasury) amount))
    (var-set unallocated-balance (+ (var-get unallocated-balance) amount))
    (ok amount)
  )
)

;; Allocate unallocated funds to a budget category (owner only)
(define-public (allocate-budget (category uint) (amount uint))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-category category) ERR_INVALID_CATEGORY)
    (asserts! (<= amount (var-get unallocated-balance)) ERR_INSUFFICIENT_BUDGET)
    (var-set unallocated-balance (- (var-get unallocated-balance) amount))
    (increase-category-budget category amount)
    (ok amount)
  )
)

;; Reallocate funds between categories (owner only)
(define-public (reallocate-budget (from-category uint) (to-category uint) (amount uint))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-category from-category) ERR_INVALID_CATEGORY)
    (asserts! (is-valid-category to-category) ERR_INVALID_CATEGORY)
    (asserts! (<= amount (get-category-budget from-category)) ERR_INSUFFICIENT_BUDGET)
    (decrease-category-budget from-category amount)
    (increase-category-budget to-category amount)
    (ok amount)
  )
)

;; =============================================
;; Public Functions -- Proposals & Voting
;; =============================================

;; Create a spending proposal (members only)
(define-public (create-proposal
    (recipient principal)
    (amount uint)
    (category uint)
    (title (string-ascii 80))
    (description (string-ascii 256))
  )
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
    )
    (asserts! (is-member tx-sender) ERR_NOT_A_MEMBER)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-category category) ERR_INVALID_CATEGORY)
    (asserts! (<= amount (get-category-budget category)) ERR_INSUFFICIENT_BUDGET)
    (asserts! (not (is-eq recipient (as-contract tx-sender))) ERR_INVALID_RECIPIENT)
    (map-set proposals proposal-id {
      proposer: tx-sender,
      recipient: recipient,
      amount: amount,
      category: category,
      title: title,
      description: description,
      status: STATUS_PENDING,
      votes-for: u0,
      votes-against: u0,
      total-votes: u0,
      created-at: stacks-block-height
    })
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

;; Vote on a proposal (members only, one vote per member per proposal)
(define-public (vote (proposal-id uint) (in-favor bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-member tx-sender) ERR_NOT_A_MEMBER)
    (asserts! (is-eq (get status proposal) STATUS_PENDING) ERR_PROPOSAL_NOT_PENDING)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    ;; Record the vote
    (map-set votes { proposal-id: proposal-id, voter: tx-sender } { in-favor: in-favor })
    ;; Update proposal vote tallies
    (map-set proposals proposal-id
      (merge proposal {
        votes-for: (if in-favor (+ (get votes-for proposal) u1) (get votes-for proposal)),
        votes-against: (if in-favor (get votes-against proposal) (+ (get votes-against proposal) u1)),
        total-votes: (+ (get total-votes proposal) u1)
      })
    )
    (ok true)
  )
)

;; Finalize a proposal -- check quorum and approval threshold, then execute or reject
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (total-members (var-get member-count))
      (total-votes (get total-votes proposal))
      (votes-for (get votes-for proposal))
      (amount (get amount proposal))
      (category (get category proposal))
      (recipient (get recipient proposal))
      ;; Calculate percentages (multiply first to avoid truncation)
      (participation-pct (if (> total-members u0) (/ (* total-votes u100) total-members) u0))
      (approval-pct (if (> total-votes u0) (/ (* votes-for u100) total-votes) u0))
    )
    (asserts! (is-member tx-sender) ERR_NOT_A_MEMBER)
    (asserts! (is-eq (get status proposal) STATUS_PENDING) ERR_PROPOSAL_NOT_PENDING)
    ;; Check quorum
    (asserts! (>= participation-pct QUORUM_THRESHOLD) ERR_QUORUM_NOT_MET)
    ;; Determine outcome
    (if (>= approval-pct APPROVAL_THRESHOLD)
      (begin
        ;; Approved -- execute the transfer
        (asserts! (<= amount (get-category-budget category)) ERR_INSUFFICIENT_BUDGET)
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (decrease-category-budget category amount)
        (var-set total-treasury (- (var-get total-treasury) amount))
        (var-set total-disbursed (+ (var-get total-disbursed) amount))
        ;; Update category disbursement tracker
        (map-set category-disbursed category
          (+ (default-to u0 (map-get? category-disbursed category)) amount)
        )
        ;; Mark proposal as executed
        (map-set proposals proposal-id (merge proposal { status: STATUS_EXECUTED }))
        (ok STATUS_EXECUTED)
      )
      (begin
        ;; Rejected
        (map-set proposals proposal-id (merge proposal { status: STATUS_REJECTED }))
        (ok STATUS_REJECTED)
      )
    )
  )
)

;; =============================================
;; Read-Only Functions
;; =============================================

;; Get full treasury overview
(define-read-only (get-treasury-summary)
  {
    total-treasury: (var-get total-treasury),
    unallocated: (var-get unallocated-balance),
    grants-budget: (var-get grants-budget),
    investments-budget: (var-get investments-budget),
    operations-budget: (var-get operations-budget),
    total-disbursed: (var-get total-disbursed),
    member-count: (var-get member-count),
    proposal-count: (var-get proposal-counter)
  }
)

;; Get budget for a specific category
(define-read-only (get-budget (category uint))
  (ok (get-category-budget category))
)

;; Get total disbursed from a specific category
(define-read-only (get-category-disbursed (category uint))
  (ok (default-to u0 (map-get? category-disbursed category)))
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Check if a principal has voted on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Check if a principal is an active member
(define-read-only (get-member-info (account principal))
  (map-get? members account)
)

;; Get the current member count
(define-read-only (get-member-count)
  (var-get member-count)
)

;; Get the current proposal count
(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)
