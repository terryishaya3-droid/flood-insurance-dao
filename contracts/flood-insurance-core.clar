;; FloodDAO - Blockchain Flood Insurance DAO Core Contract
;; Automated disaster-based insurance payouts with oracle verification

;; ============================================
;; CONSTANTS AND ERROR CODES
;; ============================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_POLICY (err u101))
(define-constant ERR_POLICY_EXPIRED (err u102))
(define-constant ERR_INSUFFICIENT_FUNDS (err u103))
(define-constant ERR_ALREADY_CLAIMED (err u104))
(define-constant ERR_NO_DISASTER_VERIFIED (err u105))
(define-constant ERR_ORACLE_NOT_AUTHORIZED (err u106))
(define-constant ERR_INVALID_PARAMETERS (err u107))
(define-constant ERR_DUPLICATE_VOTE (err u108))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u109))
(define-constant ERR_VOTING_CLOSED (err u110))
(define-constant ERR_INSUFFICIENT_STAKE (err u111))
(define-constant ERR_DUPLICATE_ORACLE (err u112))
(define-constant ERR_ZONE_MISMATCH (err u113))
(define-constant ERR_INVALID_SEVERITY (err u114))
(define-constant ERR_INSUFFICIENT_RESERVES (err u115))

;; System parameters
(define-constant MIN_POLICY_DURATION u2592000) ;; 30 days in seconds
(define-constant MAX_COVERAGE_AMOUNT u100000000000) ;; 100,000 STX in micro-STX
(define-constant MIN_PREMIUM_RATE u100) ;; 1% in basis points
(define-constant ORACLE_VERIFICATION_THRESHOLD u3)
(define-constant GOVERNANCE_QUORUM_BPS u3000) ;; 30%
(define-constant APPROVAL_THRESHOLD_BPS u6000) ;; 60%
(define-constant BLOCKS_PER_PROPOSAL u1440) ;; ~10 days
(define-constant SEVERITY_MULTIPLIER_LOW u5000) ;; 50%
(define-constant SEVERITY_MULTIPLIER_MEDIUM u7500) ;; 75%
(define-constant SEVERITY_MULTIPLIER_HIGH u10000) ;; 100%

;; ============================================
;; DATA VARIABLES
;; ============================================

(define-data-var policy-nonce uint u0)
(define-data-var disaster-nonce uint u0)
(define-data-var proposal-nonce uint u0)
(define-data-var total-staked uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var total-coverage-liability uint u0)
(define-data-var contract-paused bool false)

;; ============================================
;; DATA MAPS
;; ============================================

;; Policy tracking
(define-map policies
  uint
  {
    owner: principal,
    coverage-amount: uint,
    zone: (string-ascii 64),
    premium-paid: uint,
    start-block: uint,
    expiration-block: uint,
    active: bool,
    claimed: bool,
    claim-amount: uint
  }
)

;; User policy ownership
(define-map user-policies
  principal
  (list 50 uint)
)

;; Disaster events
(define-map disasters
  uint
  {
    zone: (string-ascii 64),
    severity: (string-ascii 16),
    verification-count: uint,
    verified: bool,
    block-height: uint,
    oracle-reporters: (list 10 principal)
  }
)

;; Oracle authorization
(define-map authorized-oracles
  principal
  {
    active: bool,
    reports-submitted: uint,
    reputation-score: uint
  }
)

;; Zone-based disaster tracking
(define-map zone-disasters
  (string-ascii 64)
  (list 20 uint)
)

;; Governance proposals
(define-map proposals
  uint
  {
    proposer: principal,
    proposal-type: (string-ascii 32),
    target: principal,
    value: uint,
    description: (string-utf8 256),
    start-block: uint,
    end-block: uint,
    yes-votes: uint,
    no-votes: uint,
    executed: bool
  }
)

;; Voting records
(define-map votes
  {proposal-id: uint, voter: principal}
  {vote: bool, weight: uint}
)

;; Staking records
(define-map stakes
  principal
  {
    amount: uint,
    stake-block: uint,
    rewards-claimed: uint
  }
)

;; Claim tracking per policy per disaster
(define-map policy-disaster-claims
  {policy-id: uint, disaster-id: uint}
  bool
)

;; ============================================
;; PRIVATE HELPER FUNCTIONS
;; ============================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (calculate-premium (coverage uint) (duration uint) (zone (string-ascii 64)))
  (let
    (
      (base-rate MIN_PREMIUM_RATE)
      (coverage-factor (/ (* coverage base-rate) u10000))
      (duration-factor (/ duration u86400))
    )
    (/ (* coverage-factor duration-factor) u365)
  )
)

(define-private (get-severity-multiplier (severity (string-ascii 16)))
  (if (is-eq severity "high")
    SEVERITY_MULTIPLIER_HIGH
    (if (is-eq severity "medium")
      SEVERITY_MULTIPLIER_MEDIUM
      SEVERITY_MULTIPLIER_LOW
    )
  )
)

(define-private (calculate-payout (coverage uint) (severity (string-ascii 16)))
  (let
    (
      (multiplier (get-severity-multiplier severity))
    )
    (/ (* coverage multiplier) u10000)
  )
)

(define-private (has-sufficient-reserves (required-amount uint))
  (let
    (
      (current-balance (var-get treasury-balance))
      (liability (var-get total-coverage-liability))
      (available (if (> current-balance liability) (- current-balance liability) u0))
    )
    (>= available required-amount)
  )
)

;; ============================================
;; POLICY MANAGEMENT FUNCTIONS
;; ============================================

(define-public (purchase-policy (coverage-amount uint) (zone (string-ascii 64)) (duration uint))
  (let
    (
      (policy-id (+ (var-get policy-nonce) u1))
      (premium (calculate-premium coverage-amount duration zone))
      (current-height stacks-block-height)
      (expiration (+ current-height duration))
      (user-policy-list (default-to (list) (map-get? user-policies tx-sender)))
    )
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    (asserts! (<= coverage-amount MAX_COVERAGE_AMOUNT) ERR_INVALID_PARAMETERS)
    (asserts! (>= duration MIN_POLICY_DURATION) ERR_INVALID_PARAMETERS)
    (asserts! (> (len zone) u0) ERR_INVALID_PARAMETERS)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    (map-set policies policy-id
      {
        owner: tx-sender,
        coverage-amount: coverage-amount,
        zone: zone,
        premium-paid: premium,
        start-block: current-height,
        expiration-block: expiration,
        active: true,
        claimed: false,
        claim-amount: u0
      }
    )
    
    (map-set user-policies tx-sender (unwrap-panic (as-max-len? (append user-policy-list policy-id) u50)))
    
    (var-set policy-nonce policy-id)
    (var-set treasury-balance (+ (var-get treasury-balance) premium))
    (var-set total-coverage-liability (+ (var-get total-coverage-liability) coverage-amount))
    
    (ok policy-id)
  )
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policies policy-id)
)

(define-read-only (get-user-policies (user principal))
  (default-to (list) (map-get? user-policies user))
)

(define-public (renew-policy (policy-id uint) (additional-duration uint))
  (let
    (
      (policy (unwrap! (map-get? policies policy-id) ERR_INVALID_POLICY))
      (premium (calculate-premium (get coverage-amount policy) additional-duration (get zone policy)))
      (new-expiration (+ (get expiration-block policy) additional-duration))
    )
    (asserts! (is-eq (get owner policy) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_INVALID_POLICY)
    (asserts! (>= additional-duration MIN_POLICY_DURATION) ERR_INVALID_PARAMETERS)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    (map-set policies policy-id
      (merge policy {expiration-block: new-expiration})
    )
    
    (var-set treasury-balance (+ (var-get treasury-balance) premium))
    
    (ok true)
  )
)

;; ============================================
;; ORACLE MANAGEMENT FUNCTIONS
;; ============================================

(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? authorized-oracles oracle)) ERR_DUPLICATE_ORACLE)
    
    (map-set authorized-oracles oracle
      {
        active: true,
        reports-submitted: u0,
        reputation-score: u100
      }
    )
    
    (ok true)
  )
)

(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (match (map-get? authorized-oracles oracle)
      oracle-data (begin
        (map-set authorized-oracles oracle
          (merge oracle-data {active: false})
        )
        (ok true)
      )
      ERR_ORACLE_NOT_AUTHORIZED
    )
  )
)

(define-read-only (is-authorized-oracle (oracle principal))
  (match (map-get? authorized-oracles oracle)
    oracle-data (get active oracle-data)
    false
  )
)

;; ============================================
;; DISASTER REPORTING FUNCTIONS
;; ============================================

(define-public (report-disaster (zone (string-ascii 64)) (severity (string-ascii 16)))
  (let
    (
      (disaster-id (+ (var-get disaster-nonce) u1))
      (oracle-info (unwrap! (map-get? authorized-oracles tx-sender) ERR_ORACLE_NOT_AUTHORIZED))
      (zone-disaster-list (default-to (list) (map-get? zone-disasters zone)))
      (current-height stacks-block-height)
    )
    (asserts! (get active oracle-info) ERR_ORACLE_NOT_AUTHORIZED)
    (asserts! (or (is-eq severity "low") (or (is-eq severity "medium") (is-eq severity "high"))) ERR_INVALID_SEVERITY)
    
    (map-set disasters disaster-id
      {
        zone: zone,
        severity: severity,
        verification-count: u1,
        verified: false,
        block-height: current-height,
        oracle-reporters: (list tx-sender)
      }
    )
    
    (map-set zone-disasters zone (unwrap-panic (as-max-len? (append zone-disaster-list disaster-id) u20)))
    
    (map-set authorized-oracles tx-sender
      (merge oracle-info {reports-submitted: (+ (get reports-submitted oracle-info) u1)})
    )
    
    (var-set disaster-nonce disaster-id)
    
    (ok disaster-id)
  )
)

(define-public (verify-disaster (disaster-id uint))
  (let
    (
      (disaster (unwrap! (map-get? disasters disaster-id) ERR_NO_DISASTER_VERIFIED))
      (oracle-info (unwrap! (map-get? authorized-oracles tx-sender) ERR_ORACLE_NOT_AUTHORIZED))
      (reporters (get oracle-reporters disaster))
    )
    (asserts! (get active oracle-info) ERR_ORACLE_NOT_AUTHORIZED)
    (asserts! (is-none (index-of reporters tx-sender)) ERR_DUPLICATE_VOTE)
    
    (let
      (
        (new-count (+ (get verification-count disaster) u1))
        (new-reporters (unwrap-panic (as-max-len? (append reporters tx-sender) u10)))
        (is-verified (>= new-count ORACLE_VERIFICATION_THRESHOLD))
      )
      (map-set disasters disaster-id
        (merge disaster
          {
            verification-count: new-count,
            verified: is-verified,
            oracle-reporters: new-reporters
          }
        )
      )
      
      (map-set authorized-oracles tx-sender
        (merge oracle-info {reports-submitted: (+ (get reports-submitted oracle-info) u1)})
      )
      
      (ok is-verified)
    )
  )
)

(define-read-only (get-disaster (disaster-id uint))
  (map-get? disasters disaster-id)
)

(define-read-only (get-zone-disasters (zone (string-ascii 64)))
  (default-to (list) (map-get? zone-disasters zone))
)

;; ============================================
;; CLAIMS PROCESSING FUNCTIONS
;; ============================================

(define-public (submit-claim (policy-id uint) (disaster-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies policy-id) ERR_INVALID_POLICY))
      (disaster (unwrap! (map-get? disasters disaster-id) ERR_NO_DISASTER_VERIFIED))
      (claim-key {policy-id: policy-id, disaster-id: disaster-id})
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get owner policy) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_INVALID_POLICY)
    (asserts! (< current-height (get expiration-block policy)) ERR_POLICY_EXPIRED)
    (asserts! (get verified disaster) ERR_NO_DISASTER_VERIFIED)
    (asserts! (is-eq (get zone policy) (get zone disaster)) ERR_ZONE_MISMATCH)
    (asserts! (is-none (map-get? policy-disaster-claims claim-key)) ERR_ALREADY_CLAIMED)
    
    (let
      (
        (payout-amount (calculate-payout (get coverage-amount policy) (get severity disaster)))
      )
      (asserts! (has-sufficient-reserves payout-amount) ERR_INSUFFICIENT_RESERVES)
      
      (try! (as-contract (stx-transfer? payout-amount tx-sender (get owner policy))))
      
      (map-set policy-disaster-claims claim-key true)
      
      (map-set policies policy-id
        (merge policy
          {
            claimed: true,
            claim-amount: (+ (get claim-amount policy) payout-amount)
          }
        )
      )
      
      (var-set treasury-balance (- (var-get treasury-balance) payout-amount))
      
      (ok payout-amount)
    )
  )
)

(define-read-only (has-claimed (policy-id uint) (disaster-id uint))
  (is-some (map-get? policy-disaster-claims {policy-id: policy-id, disaster-id: disaster-id}))
)

;; ============================================
;; GOVERNANCE FUNCTIONS
;; ============================================

(define-public (stake-tokens (amount uint))
  (let
    (
      (current-stake (default-to {amount: u0, stake-block: u0, rewards-claimed: u0} (map-get? stakes tx-sender)))
      (current-height stacks-block-height)
    )
    (asserts! (> amount u0) ERR_INVALID_PARAMETERS)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set stakes tx-sender
      {
        amount: (+ (get amount current-stake) amount),
        stake-block: current-height,
        rewards-claimed: (get rewards-claimed current-stake)
      }
    )
    
    (var-set total-staked (+ (var-get total-staked) amount))
    
    (ok true)
  )
)

(define-public (unstake-tokens (amount uint))
  (let
    (
      (current-stake (unwrap! (map-get? stakes tx-sender) ERR_INSUFFICIENT_STAKE))
    )
    (asserts! (<= amount (get amount current-stake)) ERR_INSUFFICIENT_STAKE)
    
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    (if (is-eq amount (get amount current-stake))
      (map-delete stakes tx-sender)
      (map-set stakes tx-sender
        (merge current-stake {amount: (- (get amount current-stake) amount)})
      )
    )
    
    (var-set total-staked (- (var-get total-staked) amount))
    
    (ok true)
  )
)

(define-public (create-proposal (proposal-type (string-ascii 32)) (target principal) (value uint) (description (string-utf8 256)))
  (let
    (
      (proposal-id (+ (var-get proposal-nonce) u1))
      (stake-info (unwrap! (map-get? stakes tx-sender) ERR_INSUFFICIENT_STAKE))
      (current-height stacks-block-height)
    )
    (asserts! (> (get amount stake-info) u0) ERR_INSUFFICIENT_STAKE)
    
    (map-set proposals proposal-id
      {
        proposer: tx-sender,
        proposal-type: proposal-type,
        target: target,
        value: value,
        description: description,
        start-block: current-height,
        end-block: (+ current-height BLOCKS_PER_PROPOSAL),
        yes-votes: u0,
        no-votes: u0,
        executed: false
      }
    )
    
    (var-set proposal-nonce proposal-id)
    
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-yes bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (stake-info (unwrap! (map-get? stakes tx-sender) ERR_INSUFFICIENT_STAKE))
      (vote-weight (get amount stake-info))
      (vote-key {proposal-id: proposal-id, voter: tx-sender})
      (current-height stacks-block-height)
    )
    (asserts! (< current-height (get end-block proposal)) ERR_VOTING_CLOSED)
    (asserts! (is-none (map-get? votes vote-key)) ERR_DUPLICATE_VOTE)
    (asserts! (> vote-weight u0) ERR_INSUFFICIENT_STAKE)
    
    (map-set votes vote-key {vote: vote-yes, weight: vote-weight})
    
    (if vote-yes
      (map-set proposals proposal-id
        (merge proposal {yes-votes: (+ (get yes-votes proposal) vote-weight)})
      )
      (map-set proposals proposal-id
        (merge proposal {no-votes: (+ (get no-votes proposal) vote-weight)})
      )
    )
    
    (ok true)
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (total-votes (+ (get yes-votes proposal) (get no-votes proposal)))
      (total-stake (var-get total-staked))
      (current-height stacks-block-height)
    )
    (asserts! (>= current-height (get end-block proposal)) ERR_VOTING_CLOSED)
    (asserts! (not (get executed proposal)) ERR_INVALID_PARAMETERS)
    
    (let
      (
        (quorum-met (>= (* total-votes u10000) (* total-stake GOVERNANCE_QUORUM_BPS)))
        (approved (>= (* (get yes-votes proposal) u10000) (* total-votes APPROVAL_THRESHOLD_BPS)))
      )
      (asserts! quorum-met ERR_INSUFFICIENT_STAKE)
      (asserts! approved ERR_UNAUTHORIZED)
      
      (map-set proposals proposal-id
        (merge proposal {executed: true})
      )
      
      (ok true)
    )
  )
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-stake (staker principal))
  (map-get? stakes staker)
)

;; ============================================
;; ADMIN FUNCTIONS
;; ============================================

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

(define-public (emergency-withdraw (amount uint) (recipient principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get treasury-balance)) ERR_INSUFFICIENT_FUNDS)
    
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    
    (ok true)
  )
)

;; ============================================
;; READ-ONLY QUERY FUNCTIONS
;; ============================================

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-total-staked)
  (var-get total-staked)
)

(define-read-only (get-total-liability)
  (var-get total-coverage-liability)
)

(define-read-only (get-contract-paused)
  (var-get contract-paused)
)

(define-read-only (get-policy-count)
  (var-get policy-nonce)
)

(define-read-only (get-disaster-count)
  (var-get disaster-nonce)
)

(define-read-only (get-proposal-count)
  (var-get proposal-nonce)
)

(define-read-only (calculate-premium-quote (coverage uint) (duration uint) (zone (string-ascii 64)))
  (calculate-premium coverage duration zone)
)

(define-read-only (calculate-payout-estimate (coverage uint) (severity (string-ascii 16)))
  (calculate-payout coverage severity)
)

(define-read-only (get-reserves-status)
  (let
    (
      (balance (var-get treasury-balance))
      (liability (var-get total-coverage-liability))
    )
    {
      balance: balance,
      liability: liability,
      available: (if (> balance liability) (- balance liability) u0),
      reserve-ratio: (if (> liability u0) (/ (* balance u10000) liability) u0)
    }
  )
)

;; title: flood-insurance-core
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

