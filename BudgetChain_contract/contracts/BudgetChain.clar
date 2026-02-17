;; title: BudgetChain
;; version: 1.0.0
;; summary: Participatory budgeting protocol for community spending priorities
;; description:
;;   BudgetChain enables communities to propose, vote on, and execute spending
;;   proposals from a shared treasury. Token-holders participate in governance
;;   by submitting proposals and casting weighted votes. A configurable quorum
;;   and approval threshold ensure legitimate outcomes, while an on-chain
;;   treasury ledger provides full transparency.

;; ============================================================
;;  CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-ALREADY-MEMBER        (err u101))
(define-constant ERR-NOT-MEMBER            (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND    (err u103))
(define-constant ERR-VOTING-CLOSED         (err u104))
(define-constant ERR-VOTING-OPEN           (err u105))
(define-constant ERR-ALREADY-VOTED         (err u106))
(define-constant ERR-INSUFFICIENT-FUNDS    (err u107))
(define-constant ERR-PROPOSAL-EXECUTED     (err u108))
(define-constant ERR-PROPOSAL-REJECTED     (err u109))
(define-constant ERR-INVALID-AMOUNT        (err u110))
(define-constant ERR-INVALID-DURATION      (err u111))
(define-constant ERR-QUORUM-NOT-MET        (err u112))
(define-constant ERR-THRESHOLD-NOT-MET     (err u113))
(define-constant ERR-ZERO-VOTING-POWER     (err u114))
(define-constant ERR-DEPOSIT-FAILED        (err u115))

;; Proposal lifecycle states
(define-constant STATUS-ACTIVE   u1)
(define-constant STATUS-PASSED   u2)
(define-constant STATUS-REJECTED u3)
(define-constant STATUS-EXECUTED u4)

;; Governance defaults (owner can update via setters)
(define-constant DEFAULT-VOTING-PERIOD  u144)   ;; ~1 day at 10-min blocks
(define-constant DEFAULT-QUORUM-PCT     u20)    ;; 20 % of total voting power
(define-constant DEFAULT-THRESHOLD-PCT  u51)    ;; simple majority

;; ============================================================
;;  DATA VARS
;; ============================================================

(define-data-var treasury-balance    uint u0)
(define-data-var proposal-count      uint u0)
(define-data-var total-voting-power  uint u0)
(define-data-var voting-period       uint DEFAULT-VOTING-PERIOD)
(define-data-var quorum-pct          uint DEFAULT-QUORUM-PCT)
(define-data-var threshold-pct       uint DEFAULT-THRESHOLD-PCT)

;; ============================================================
;;  DATA MAPS
;; ============================================================

;; Community members and their voting power (token balance proxy)
(define-map members
  { address: principal }
  { voting-power: uint, joined-at: uint })

;; Spending proposals
(define-map proposals
  { id: uint }
  {
    proposer:     principal,
    title:        (string-ascii 64),
    description:  (string-ascii 256),
    amount:       uint,
    recipient:    principal,
    votes-for:    uint,
    votes-against: uint,
    status:       uint,
    created-at:   uint,
    end-block:    uint
  })

;; Prevent double-voting: member -> proposal -> bool
(define-map votes-cast
  { voter: principal, proposal-id: uint }
  { support: bool, power: uint })

;; Treasury deposit history
(define-map deposit-log
  { index: uint }
  { depositor: principal, amount: uint, block: uint })

(define-data-var deposit-count uint u0)

;; ============================================================
;;  PRIVATE HELPERS
;; ============================================================

(define-private (is-owner)
  (is-eq tx-sender CONTRACT-OWNER))

(define-private (is-member (addr principal))
  (is-some (map-get? members { address: addr })))

(define-private (get-voting-power (addr principal))
  (default-to u0
    (get voting-power (map-get? members { address: addr }))))

(define-private (proposal-exists (id uint))
  (is-some (map-get? proposals { id: id })))

(define-private (voting-open (id uint))
  (match (map-get? proposals { id: id })
    proposal (and
               (is-eq (get status proposal) STATUS-ACTIVE)
               (<= stacks-block-height (get end-block proposal)))
    false))

;; Integer percentage: (numerator * 100) / denominator >= pct
(define-private (pct-gte (numerator uint) (denominator uint) (pct uint))
  (if (is-eq denominator u0)
    false
    (>= (* numerator u100) (* denominator pct))))

;; ============================================================
;;  GOVERNANCE SETTERS  (owner only)
;; ============================================================

(define-public (set-voting-period (blocks uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> blocks u0) ERR-INVALID-DURATION)
    (var-set voting-period blocks)
    (ok blocks)))

(define-public (set-quorum-pct (pct uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (and (> pct u0) (<= pct u100)) ERR-INVALID-AMOUNT)
    (var-set quorum-pct pct)
    (ok pct)))

(define-public (set-threshold-pct (pct uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (and (> pct u0) (<= pct u100)) ERR-INVALID-AMOUNT)
    (var-set threshold-pct pct)
    (ok pct)))

;; ============================================================
;;  MEMBERSHIP MANAGEMENT
;; ============================================================

;; Owner registers a new member with initial voting power
(define-public (add-member (addr principal) (power uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-member addr)) ERR-ALREADY-MEMBER)
    (asserts! (> power u0) ERR-ZERO-VOTING-POWER)
    (map-set members
      { address: addr }
      { voting-power: power, joined-at: stacks-block-height })
    (var-set total-voting-power (+ (var-get total-voting-power) power))
    (ok power)))

;; Owner updates an existing member's voting power
(define-public (update-voting-power (addr principal) (new-power uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-member addr) ERR-NOT-MEMBER)
    (asserts! (> new-power u0) ERR-ZERO-VOTING-POWER)
    (let ((old-power (get-voting-power addr)))
      (map-set members
        { address: addr }
        { voting-power: new-power,
          joined-at: (default-to stacks-block-height
                       (get joined-at (map-get? members { address: addr }))) })
      (var-set total-voting-power
        (+ (- (var-get total-voting-power) old-power) new-power))
      (ok new-power))))

;; Owner removes a member
(define-public (remove-member (addr principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-member addr) ERR-NOT-MEMBER)
    (let ((power (get-voting-power addr)))
      (map-delete members { address: addr })
      (var-set total-voting-power (- (var-get total-voting-power) power))
      (ok power))))

;; ============================================================
;;  TREASURY
;; ============================================================

;; Any principal can deposit STX into the treasury
(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (let ((idx (var-get deposit-count)))
      (map-set deposit-log
        { index: idx }
        { depositor: tx-sender, amount: amount, block: stacks-block-height })
      (var-set deposit-count (+ idx u1)))
    (ok amount)))

;; ============================================================
;;  PROPOSALS
;; ============================================================

;; Any member can submit a spending proposal
(define-public (submit-proposal
    (title       (string-ascii 64))
    (description (string-ascii 256))
    (amount      uint)
    (recipient   principal))
  (begin
    (asserts! (is-member tx-sender) ERR-NOT-MEMBER)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-FUNDS)
    (let ((id (var-get proposal-count)))
      (map-set proposals
        { id: id }
        {
          proposer:      tx-sender,
          title:         title,
          description:   description,
          amount:        amount,
          recipient:     recipient,
          votes-for:     u0,
          votes-against: u0,
          status:        STATUS-ACTIVE,
          created-at:    stacks-block-height,
          end-block:     (+ stacks-block-height (var-get voting-period))
        })
      (var-set proposal-count (+ id u1))
      (ok id))))

;; ============================================================
;;  VOTING
;; ============================================================

;; Cast a vote on an active proposal (support = true -> for, false -> against)
(define-public (cast-vote (proposal-id uint) (support bool))
  (begin
    (asserts! (is-member tx-sender) ERR-NOT-MEMBER)
    (asserts! (proposal-exists proposal-id) ERR-PROPOSAL-NOT-FOUND)
    (asserts! (voting-open proposal-id) ERR-VOTING-CLOSED)
    (asserts! (is-none (map-get? votes-cast
                { voter: tx-sender, proposal-id: proposal-id }))
              ERR-ALREADY-VOTED)
    (let
      ((power    (get-voting-power tx-sender))
       (proposal (unwrap! (map-get? proposals { id: proposal-id })
                          ERR-PROPOSAL-NOT-FOUND)))
      (asserts! (> power u0) ERR-ZERO-VOTING-POWER)
      ;; Record the vote
      (map-set votes-cast
        { voter: tx-sender, proposal-id: proposal-id }
        { support: support, power: power })
      ;; Tally
      (if support
        (map-set proposals { id: proposal-id }
          (merge proposal { votes-for: (+ (get votes-for proposal) power) }))
        (map-set proposals { id: proposal-id }
          (merge proposal { votes-against: (+ (get votes-against proposal) power) })))
      (ok power))))

;; ============================================================
;;  FINALISATION & EXECUTION
;; ============================================================

;; Anyone can finalize a proposal once its voting window has closed
(define-public (finalize-proposal (proposal-id uint))
  (begin
    (asserts! (proposal-exists proposal-id) ERR-PROPOSAL-NOT-FOUND)
    (let ((proposal (unwrap! (map-get? proposals { id: proposal-id })
                             ERR-PROPOSAL-NOT-FOUND)))
      (asserts! (is-eq (get status proposal) STATUS-ACTIVE) ERR-VOTING-OPEN)
      (asserts! (> stacks-block-height (get end-block proposal)) ERR-VOTING-OPEN)
      (let
        ((total-votes (+ (get votes-for proposal) (get votes-against proposal)))
         (tvp         (var-get total-voting-power)))
        ;; Determine outcome
        (if (and
              (pct-gte total-votes tvp (var-get quorum-pct))
              (pct-gte (get votes-for proposal) total-votes (var-get threshold-pct)))
          ;; PASSED
          (begin
            (map-set proposals { id: proposal-id }
              (merge proposal { status: STATUS-PASSED }))
            (ok STATUS-PASSED))
          ;; REJECTED
          (begin
            (map-set proposals { id: proposal-id }
              (merge proposal { status: STATUS-REJECTED }))
            (ok STATUS-REJECTED)))))))

;; Execute a passed proposal - transfers STX from contract to recipient
(define-public (execute-proposal (proposal-id uint))
  (begin
    (asserts! (proposal-exists proposal-id) ERR-PROPOSAL-NOT-FOUND)
    (let ((proposal (unwrap! (map-get? proposals { id: proposal-id })
                             ERR-PROPOSAL-NOT-FOUND)))
      (asserts! (is-eq (get status proposal) STATUS-PASSED)
                (if (is-eq (get status proposal) STATUS-EXECUTED)
                  ERR-PROPOSAL-EXECUTED
                  ERR-PROPOSAL-REJECTED))
      (asserts! (<= (get amount proposal) (var-get treasury-balance))
                ERR-INSUFFICIENT-FUNDS)
      ;; Transfer funds
      (try! (as-contract
              (stx-transfer? (get amount proposal)
                             tx-sender
                             (get recipient proposal))))
      ;; Update state
      (var-set treasury-balance
        (- (var-get treasury-balance) (get amount proposal)))
      (map-set proposals { id: proposal-id }
        (merge proposal { status: STATUS-EXECUTED }))
      (ok (get amount proposal)))))

;; ============================================================
;;  READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance)))

(define-read-only (get-proposal (id uint))
  (ok (map-get? proposals { id: id })))

(define-read-only (get-proposal-count)
  (ok (var-get proposal-count)))

(define-read-only (get-member (addr principal))
  (ok (map-get? members { address: addr })))

(define-read-only (get-total-voting-power)
  (ok (var-get total-voting-power)))

(define-read-only (get-vote (voter principal) (proposal-id uint))
  (ok (map-get? votes-cast { voter: voter, proposal-id: proposal-id })))

(define-read-only (get-governance-params)
  (ok {
    voting-period:  (var-get voting-period),
    quorum-pct:     (var-get quorum-pct),
    threshold-pct:  (var-get threshold-pct)
  }))

(define-read-only (get-deposit (index uint))
  (ok (map-get? deposit-log { index: index })))

(define-read-only (get-deposit-count)
  (ok (var-get deposit-count)))

;; Convenience: check whether a proposal is still in its voting window
(define-read-only (is-voting-open (proposal-id uint))
  (ok (voting-open proposal-id)))
