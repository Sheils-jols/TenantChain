;; title: TenantChain
;; version: 1.0.0
;; summary: Residential building governance with token-weighted tenant participation
;; description: A smart contract enabling token-weighted tenant voting on property decisions
;;              and shared treasury management for building governance

;; ===========================
;; CONSTANTS
;; ===========================

(define-constant contract-owner tx-sender)

;; Error codes
(define-constant err-owner-only          (err u100))
(define-constant err-not-found           (err u101))
(define-constant err-already-voted       (err u102))
(define-constant err-proposal-not-active (err u103))
(define-constant err-insufficient-funds  (err u104))
(define-constant err-unauthorized        (err u105))
(define-constant err-invalid-amount      (err u106))
(define-constant err-proposal-ended      (err u107))
(define-constant err-already-tenant      (err u108))
(define-constant err-not-tenant          (err u109))
(define-constant err-invalid-param       (err u110))
(define-constant err-self-transfer       (err u111))
(define-constant err-transfer-failed     (err u112))

;; Governance parameters
(define-constant voting-period           u1008)   ;; ~1 week at ~10 min/block
(define-constant min-token-threshold     u1)       ;; minimum tokens to vote
(define-constant quorum-percent          u20)      ;; 20% of total tokens for quorum
(define-constant approval-percent        u50)      ;; >50% of cast votes to approve
(define-constant max-tokens-per-tenant   u1000)    ;; max governance tokens per tenant

;; ===========================
;; TOKEN DEFINITION
;; ===========================

(define-fungible-token tenant-token)

;; ===========================
;; DATA VARS
;; ===========================

(define-data-var proposal-nonce        uint u0)
(define-data-var total-treasury-funds  uint u0)
(define-data-var total-token-supply    uint u0)

;; ===========================
;; DATA MAPS
;; ===========================

;; Tenant registry
(define-map tenants
  principal
  {
    is-active:    bool,
    unit-number:  (string-ascii 10),
    token-balance: uint,
    joined-at:    uint,
    contributions: uint
  }
)

;; Governance proposals
(define-map proposals
  uint
  {
    proposer:       principal,
    title:          (string-ascii 100),
    description:    (string-ascii 500),
    category:       (string-ascii 30),
    funding-amount: uint,
    recipient:      principal,
    votes-for:      uint,
    votes-against:  uint,
    status:         (string-ascii 20),
    created-at:     uint,
    end-block:      uint
  }
)

;; Vote records - stores weighted vote amount
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote-for: bool, weight: uint }
)

;; Treasury spending history
(define-map treasury-transactions
  uint
  {
    proposal-id: uint,
    recipient:   principal,
    amount:      uint,
    executed-at: uint
  }
)

(define-data-var tx-nonce uint u0)

;; ===========================
;; PRIVATE HELPERS
;; ===========================

(define-private (is-active-tenant (addr principal))
  (match (map-get? tenants addr)
    tenant-data (get is-active tenant-data)
    false
  )
)

(define-private (get-token-weight (addr principal))
  (match (map-get? tenants addr)
    tenant-data (get token-balance tenant-data)
    u0
  )
)

(define-private (calculate-quorum-threshold)
  (/ (* (var-get total-token-supply) quorum-percent) u100)
)

;; ===========================
;; PUBLIC FUNCTIONS
;; ===========================

;; --- Tenant Management ---

;; Owner registers a new tenant and mints governance tokens
(define-public (register-tenant (tenant principal) (unit-number (string-ascii 10)) (initial-tokens uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? tenants tenant)) err-already-tenant)
    (asserts! (> initial-tokens u0) err-invalid-amount)
    (asserts! (<= initial-tokens max-tokens-per-tenant) err-invalid-amount)

    (try! (ft-mint? tenant-token initial-tokens tenant))

    (map-set tenants tenant {
      is-active:     true,
      unit-number:   unit-number,
      token-balance: initial-tokens,
      joined-at:     burn-block-height,
      contributions: u0
    })

    (var-set total-token-supply (+ (var-get total-token-supply) initial-tokens))
    (ok initial-tokens)
  )
)

;; Owner deactivates a tenant (tokens remain but cannot participate)
(define-public (deactivate-tenant (tenant principal))
  (let
    ((tenant-data (unwrap! (map-get? tenants tenant) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get is-active tenant-data) err-not-tenant)

    (map-set tenants tenant (merge tenant-data { is-active: false }))
    (ok true)
  )
)

;; Owner mints additional tokens for a tenant (rewards, adjustments)
(define-public (mint-tokens (tenant principal) (amount uint))
  (let
    ((tenant-data (unwrap! (map-get? tenants tenant) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get is-active tenant-data) err-not-tenant)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= (+ (get token-balance tenant-data) amount) max-tokens-per-tenant) err-invalid-amount)

    (try! (ft-mint? tenant-token amount tenant))

    (map-set tenants tenant
      (merge tenant-data { token-balance: (+ (get token-balance tenant-data) amount) })
    )
    (var-set total-token-supply (+ (var-get total-token-supply) amount))
    (ok amount)
  )
)

;; Tenant-to-tenant token transfer (delegate voting power)
(define-public (transfer-tokens (amount uint) (recipient principal))
  (let
    (
      (sender-data   (unwrap! (map-get? tenants tx-sender) err-not-tenant))
      (recipient-data (unwrap! (map-get? tenants recipient) err-not-found))
    )
    (asserts! (get is-active sender-data) err-not-tenant)
    (asserts! (not (is-eq tx-sender recipient)) err-self-transfer)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= (get token-balance sender-data) amount) err-insufficient-funds)

    (try! (ft-transfer? tenant-token amount tx-sender recipient))

    (map-set tenants tx-sender
      (merge sender-data { token-balance: (- (get token-balance sender-data) amount) })
    )
    (map-set tenants recipient
      (merge recipient-data { token-balance: (+ (get token-balance recipient-data) amount) })
    )
    (ok amount)
  )
)

;; --- Treasury Management ---

;; Any active tenant can contribute STX to the shared treasury
(define-public (contribute-to-treasury (amount uint))
  (let
    ((tenant-data (unwrap! (map-get? tenants tx-sender) err-not-tenant)))
    (asserts! (get is-active tenant-data) err-not-tenant)
    (asserts! (> amount u0) err-invalid-amount)

    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    (var-set total-treasury-funds (+ (var-get total-treasury-funds) amount))
    (map-set tenants tx-sender
      (merge tenant-data { contributions: (+ (get contributions tenant-data) amount) })
    )
    (ok amount)
  )
)

;; --- Governance Proposals ---

;; Active tenant submits a proposal for a building decision
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (category (string-ascii 30))
    (funding-amount uint)
    (recipient principal))
  (let
    (
      (tenant-data (unwrap! (map-get? tenants tx-sender) err-not-tenant))
      (proposal-id (+ (var-get proposal-nonce) u1))
    )
    (asserts! (get is-active tenant-data) err-not-tenant)
    (asserts! (>= (get token-balance tenant-data) min-token-threshold) err-unauthorized)
    (asserts! (<= funding-amount (var-get total-treasury-funds)) err-insufficient-funds)

    (map-set proposals proposal-id {
      proposer:       tx-sender,
      title:          title,
      description:    description,
      category:       category,
      funding-amount: funding-amount,
      recipient:      recipient,
      votes-for:      u0,
      votes-against:  u0,
      status:         "active",
      created-at:     burn-block-height,
      end-block:      (+ burn-block-height voting-period)
    })

    (var-set proposal-nonce proposal-id)
    (ok proposal-id)
  )
)

;; Active tenant casts a token-weighted vote on a proposal
(define-public (cast-vote (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal    (unwrap! (map-get? proposals proposal-id) err-not-found))
      (tenant-data (unwrap! (map-get? tenants tx-sender) err-not-tenant))
      (vote-key    { proposal-id: proposal-id, voter: tx-sender })
      (weight      (get token-balance tenant-data))
    )
    (asserts! (get is-active tenant-data) err-not-tenant)
    (asserts! (is-eq (get status proposal) "active") err-proposal-not-active)
    (asserts! (< burn-block-height (get end-block proposal)) err-proposal-ended)
    (asserts! (is-none (map-get? votes vote-key)) err-already-voted)
    (asserts! (>= weight min-token-threshold) err-unauthorized)

    (map-set votes vote-key { vote-for: vote-for, weight: weight })

    (map-set proposals proposal-id
      (merge proposal {
        votes-for:     (if vote-for (+ (get votes-for proposal) weight) (get votes-for proposal)),
        votes-against: (if vote-for (get votes-against proposal) (+ (get votes-against proposal) weight))
      })
    )

    (ok weight)
  )
)

;; Finalize a proposal once its voting period has ended
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal        (unwrap! (map-get? proposals proposal-id) err-not-found))
      (total-voted     (+ (get votes-for proposal) (get votes-against proposal)))
      (quorum-required (calculate-quorum-threshold))
      (approved        (and
                         (>= total-voted quorum-required)
                         (> (* (get votes-for proposal) u100)
                            (* total-voted approval-percent))))
    )
    (asserts! (is-eq (get status proposal) "active") err-proposal-not-active)
    (asserts! (>= burn-block-height (get end-block proposal)) err-proposal-not-active)

    (map-set proposals proposal-id
      (merge proposal {
        status: (if approved "approved" "rejected")
      })
    )
    (ok approved)
  )
)

;; Execute an approved proposal - release treasury funds to the recipient
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
      (tx-id    (+ (var-get tx-nonce) u1))
    )
    (asserts! (is-eq (get status proposal) "approved") err-proposal-not-active)
    (asserts! (<= (get funding-amount proposal) (var-get total-treasury-funds)) err-insufficient-funds)

    (try! (as-contract
      (stx-transfer? (get funding-amount proposal) tx-sender (get recipient proposal))
    ))

    (var-set total-treasury-funds (- (var-get total-treasury-funds) (get funding-amount proposal)))

    (map-set proposals proposal-id
      (merge proposal { status: "executed" })
    )

    (map-set treasury-transactions tx-id {
      proposal-id: proposal-id,
      recipient:   (get recipient proposal),
      amount:      (get funding-amount proposal),
      executed-at: burn-block-height
    })

    (var-set tx-nonce tx-id)
    (ok (get funding-amount proposal))
  )
)

;; ===========================
;; READ-ONLY FUNCTIONS
;; ===========================

;; Get tenant details
(define-read-only (get-tenant (addr principal))
  (ok (map-get? tenants addr))
)

;; Check if address is an active tenant
(define-read-only (is-tenant-active (addr principal))
  (ok (is-active-tenant addr))
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (ok (map-get? proposals proposal-id))
)

;; Get a tenant's vote on a specific proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (ok (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

;; Get current treasury balance
(define-read-only (get-treasury-balance)
  (ok (var-get total-treasury-funds))
)

;; Get total governance token supply
(define-read-only (get-total-token-supply)
  (ok (var-get total-token-supply))
)

;; Get current proposal count
(define-read-only (get-proposal-count)
  (ok (var-get proposal-nonce))
)

;; Get detailed voting status for a proposal
(define-read-only (get-voting-status (proposal-id uint))
  (let
    ((proposal (unwrap! (map-get? proposals proposal-id) err-not-found)))
    (ok {
      status:           (get status proposal),
      votes-for:        (get votes-for proposal),
      votes-against:    (get votes-against proposal),
      total-voted:      (+ (get votes-for proposal) (get votes-against proposal)),
      quorum-required:  (calculate-quorum-threshold),
      quorum-reached:   (>= (+ (get votes-for proposal) (get votes-against proposal)) (calculate-quorum-threshold)),
      blocks-remaining: (if (>= burn-block-height (get end-block proposal))
                           u0
                           (- (get end-block proposal) burn-block-height))
    })
  )
)

;; Get a treasury transaction record
(define-read-only (get-treasury-transaction (tx-id uint))
  (ok (map-get? treasury-transactions tx-id))
)

;; Get total treasury transaction count
(define-read-only (get-transaction-count)
  (ok (var-get tx-nonce))
)

;; Get a tenant's current token balance via fungible token
(define-read-only (get-token-balance (addr principal))
  (ok (ft-get-balance tenant-token addr))
)
