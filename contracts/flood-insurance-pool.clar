;; Flood Insurance DAO Smart Contract
;; A community-driven insurance pool for flood-affected regions with on-chain claim validation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-member (err u101))
(define-constant err-already-member (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-policy-not-found (err u105))
(define-constant err-policy-expired (err u106))
(define-constant err-policy-exists (err u107))
(define-constant err-claim-not-found (err u108))
(define-constant err-claim-already-voted (err u109))
(define-constant err-claim-already-processed (err u110))
(define-constant err-invalid-claim (err u111))
(define-constant err-insufficient-coverage (err u112))
(define-constant err-pool-depleted (err u113))
(define-constant err-invalid-vote (err u114))
(define-constant err-premium-paid (err u115))
(define-constant err-withdrawal-locked (err u116))

;; Minimum and maximum values
(define-constant min-contribution u1000000) ;; 1 STX minimum
(define-constant min-premium u100000) ;; 0.1 STX minimum premium
(define-constant min-coverage u5000000) ;; 5 STX minimum coverage
(define-constant max-coverage u100000000) ;; 100 STX max coverage per policy
(define-constant premium-period u4320) ;; ~30 days in blocks
(define-constant voting-period u1440) ;; ~10 days in blocks
(define-constant vote-threshold u66) ;; 66% approval needed
(define-constant withdrawal-lockup u8640) ;; ~60 days in blocks

;; Data variables
(define-data-var pool-balance uint u0)
(define-data-var total-members uint u0)
(define-data-var total-policies uint u0)
(define-data-var total-claims uint u0)
(define-data-var claim-counter uint u0)
(define-data-var policy-counter uint u0)

;; Data maps
(define-map members
  principal
  {
    contribution: uint,
    joined-at: uint,
    active: bool,
    total-votes: uint
  }
)

(define-map policies
  uint
  {
    holder: principal,
    coverage-amount: uint,
    premium-amount: uint,
    start-block: uint,
    last-premium-block: uint,
    active: bool,
    total-paid: uint
  }
)

(define-map policy-by-holder
  principal
  uint
)

(define-map claims
  uint
  {
    policy-id: uint,
    claimant: principal,
    amount: uint,
    description: (string-ascii 256),
    evidence-hash: (string-ascii 64),
    submitted-at: uint,
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    status: (string-ascii 20),
    processed-at: uint
  }
)

(define-map claim-votes
  { claim-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

;; Private functions
(define-private (calculate-premium (coverage uint))
  (/ (* coverage u5) u100) ;; 5% of coverage amount annually
)

(define-private (is-policy-active (policy-id uint))
  (match (map-get? policies policy-id)
    policy
      (and
        (get active policy)
        (<= (- stacks-block-height (get last-premium-block policy)) premium-period)
      )
    false
  )
)

(define-private (has-sufficient-pool (amount uint))
  (>= (var-get pool-balance) amount)
)

(define-private (calculate-vote-percentage (votes-for uint) (total-votes uint))
  (if (is-eq total-votes u0)
    u0
    (/ (* votes-for u100) total-votes)
  )
)

;; Read-only functions
(define-read-only (get-pool-balance)
  (ok (var-get pool-balance))
)

(define-read-only (get-total-members)
  (ok (var-get total-members))
)

(define-read-only (get-total-policies)
  (ok (var-get total-policies))
)

(define-read-only (get-total-claims)
  (ok (var-get total-claims))
)

(define-read-only (get-member-info (member principal))
  (ok (map-get? members member))
)

(define-read-only (is-member (address principal))
  (match (map-get? members address)
    member (ok (get active member))
    (ok false)
  )
)

(define-read-only (get-policy-details (policy-id uint))
  (ok (map-get? policies policy-id))
)

(define-read-only (get-policy-by-holder (holder principal))
  (ok (map-get? policy-by-holder holder))
)

(define-read-only (get-claim-details (claim-id uint))
  (ok (map-get? claims claim-id))
)

(define-read-only (get-claim-vote (claim-id uint) (voter principal))
  (ok (map-get? claim-votes { claim-id: claim-id, voter: voter }))
)

(define-read-only (check-policy-status (policy-id uint))
  (ok (is-policy-active policy-id))
)

(define-read-only (get-required-premium (coverage uint))
  (ok (calculate-premium coverage))
)

;; Public functions
(define-public (join-pool (contribution uint))
  (let
    (
      (sender tx-sender)
      (existing-member (map-get? members sender))
    )
    (asserts! (is-none existing-member) err-already-member)
    (asserts! (>= contribution min-contribution) err-invalid-amount)
    
    (try! (stx-transfer? contribution sender (as-contract tx-sender)))
    
    (map-set members sender {
      contribution: contribution,
      joined-at: stacks-block-height,
      active: true,
      total-votes: u0
    })
    
    (var-set pool-balance (+ (var-get pool-balance) contribution))
    (var-set total-members (+ (var-get total-members) u1))
    
    (ok true)
  )
)

(define-public (add-contribution (amount uint))
  (let
    (
      (sender tx-sender)
      (member-data (unwrap! (map-get? members sender) err-not-member))
    )
    (asserts! (get active member-data) err-not-member)
    (asserts! (> amount u0) err-invalid-amount)
    
    (try! (stx-transfer? amount sender (as-contract tx-sender)))
    
    (map-set members sender
      (merge member-data {
        contribution: (+ (get contribution member-data) amount)
      })
    )
    
    (var-set pool-balance (+ (var-get pool-balance) amount))
    
    (ok true)
  )
)

(define-public (purchase-policy (coverage-amount uint))
  (let
    (
      (sender tx-sender)
      (existing-policy (map-get? policy-by-holder sender))
      (premium (calculate-premium coverage-amount))
      (new-policy-id (+ (var-get policy-counter) u1))
    )
    (asserts! (is-none existing-policy) err-policy-exists)
    (asserts! (>= coverage-amount min-coverage) err-invalid-amount)
    (asserts! (<= coverage-amount max-coverage) err-invalid-amount)
    (asserts! (>= premium min-premium) err-invalid-amount)
    
    (try! (stx-transfer? premium sender (as-contract tx-sender)))
    
    (map-set policies new-policy-id {
      holder: sender,
      coverage-amount: coverage-amount,
      premium-amount: premium,
      start-block: stacks-block-height,
      last-premium-block: stacks-block-height,
      active: true,
      total-paid: premium
    })
    
    (map-set policy-by-holder sender new-policy-id)
    
    (var-set pool-balance (+ (var-get pool-balance) premium))
    (var-set policy-counter new-policy-id)
    (var-set total-policies (+ (var-get total-policies) u1))
    
    (ok new-policy-id)
  )
)

(define-public (pay-premium (policy-id uint))
  (let
    (
      (sender tx-sender)
      (policy-data (unwrap! (map-get? policies policy-id) err-policy-not-found))
      (premium (get premium-amount policy-data))
    )
    (asserts! (is-eq sender (get holder policy-data)) err-owner-only)
    (asserts! (get active policy-data) err-policy-expired)
    (asserts! (> (- stacks-block-height (get last-premium-block policy-data)) (/ premium-period u2)) err-premium-paid)
    
    (try! (stx-transfer? premium sender (as-contract tx-sender)))
    
    (map-set policies policy-id
      (merge policy-data {
        last-premium-block: stacks-block-height,
        total-paid: (+ (get total-paid policy-data) premium)
      })
    )
    
    (var-set pool-balance (+ (var-get pool-balance) premium))
    
    (ok true)
  )
)

(define-public (submit-claim (policy-id uint) (claim-amount uint) (description (string-ascii 256)) (evidence-hash (string-ascii 64)))
  (let
    (
      (sender tx-sender)
      (policy-data (unwrap! (map-get? policies policy-id) err-policy-not-found))
      (new-claim-id (+ (var-get claim-counter) u1))
    )
    (asserts! (is-eq sender (get holder policy-data)) err-owner-only)
    (asserts! (is-policy-active policy-id) err-policy-expired)
    (asserts! (> claim-amount u0) err-invalid-amount)
    (asserts! (<= claim-amount (get coverage-amount policy-data)) err-insufficient-coverage)
    (asserts! (has-sufficient-pool claim-amount) err-pool-depleted)
    
    (map-set claims new-claim-id {
      policy-id: policy-id,
      claimant: sender,
      amount: claim-amount,
      description: description,
      evidence-hash: evidence-hash,
      submitted-at: stacks-block-height,
      votes-for: u0,
      votes-against: u0,
      total-voters: u0,
      status: "pending",
      processed-at: u0
    })
    
    (var-set claim-counter new-claim-id)
    (var-set total-claims (+ (var-get total-claims) u1))
    
    (ok new-claim-id)
  )
)

(define-public (vote-on-claim (claim-id uint) (approve bool))
  (let
    (
      (sender tx-sender)
      (member-data (unwrap! (map-get? members sender) err-not-member))
      (claim-data (unwrap! (map-get? claims claim-id) err-claim-not-found))
      (existing-vote (map-get? claim-votes { claim-id: claim-id, voter: sender }))
    )
    (asserts! (get active member-data) err-not-member)
    (asserts! (is-none existing-vote) err-claim-already-voted)
    (asserts! (is-eq (get status claim-data) "pending") err-claim-already-processed)
    (asserts! (<= (- stacks-block-height (get submitted-at claim-data)) voting-period) err-invalid-claim)
    
    (map-set claim-votes { claim-id: claim-id, voter: sender }
      { vote: approve, voted-at: stacks-block-height }
    )
    
    (map-set members sender
      (merge member-data {
        total-votes: (+ (get total-votes member-data) u1)
      })
    )
    
    (map-set claims claim-id
      (merge claim-data {
        votes-for: (if approve (+ (get votes-for claim-data) u1) (get votes-for claim-data)),
        votes-against: (if approve (get votes-against claim-data) (+ (get votes-against claim-data) u1)),
        total-voters: (+ (get total-voters claim-data) u1)
      })
    )
    
    (ok true)
  )
)

(define-public (process-claim (claim-id uint))
  (let
    (
      (claim-data (unwrap! (map-get? claims claim-id) err-claim-not-found))
      (policy-data (unwrap! (map-get? policies (get policy-id claim-data)) err-policy-not-found))
      (total-votes (+ (get votes-for claim-data) (get votes-against claim-data)))
      (approval-percentage (calculate-vote-percentage (get votes-for claim-data) total-votes))
      (claim-amount (get amount claim-data))
      (claimant (get claimant claim-data))
    )
    (asserts! (is-eq (get status claim-data) "pending") err-claim-already-processed)
    (asserts! (> total-votes u0) err-invalid-vote)
    
    (if (>= approval-percentage vote-threshold)
      (begin
        (asserts! (has-sufficient-pool claim-amount) err-pool-depleted)
        (try! (as-contract (stx-transfer? claim-amount tx-sender claimant)))
        
        (map-set claims claim-id
          (merge claim-data {
            status: "approved",
            processed-at: stacks-block-height
          })
        )
        
        (map-set policies (get policy-id claim-data)
          (merge policy-data {
            active: false
          })
        )
        
        (var-set pool-balance (- (var-get pool-balance) claim-amount))
        
        (ok true)
      )
      (begin
        (map-set claims claim-id
          (merge claim-data {
            status: "rejected",
            processed-at: stacks-block-height
          })
        )
        (ok false)
      )
    )
  )
)

(define-public (deactivate-policy (policy-id uint))
  (let
    (
      (sender tx-sender)
      (policy-data (unwrap! (map-get? policies policy-id) err-policy-not-found))
    )
    (asserts! (is-eq sender (get holder policy-data)) err-owner-only)
    (asserts! (get active policy-data) err-policy-expired)
    
    (map-set policies policy-id
      (merge policy-data {
        active: false
      })
    )
    
    (ok true)
  )
)

(define-public (withdraw-contribution (amount uint))
  (let
    (
      (sender tx-sender)
      (member-data (unwrap! (map-get? members sender) err-not-member))
      (contribution (get contribution member-data))
      (joined-at (get joined-at member-data))
    )
    (asserts! (get active member-data) err-not-member)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount contribution) err-insufficient-funds)
    (asserts! (>= (- stacks-block-height joined-at) withdrawal-lockup) err-withdrawal-locked)
    (asserts! (has-sufficient-pool amount) err-pool-depleted)
    
    (try! (as-contract (stx-transfer? amount tx-sender sender)))
    
    (map-set members sender
      (merge member-data {
        contribution: (- contribution amount),
        active: (if (is-eq amount contribution) false true)
      })
    )
    
    (var-set pool-balance (- (var-get pool-balance) amount))
    
    (ok true)
  )
)

;; title: flood-insurance-pool
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

