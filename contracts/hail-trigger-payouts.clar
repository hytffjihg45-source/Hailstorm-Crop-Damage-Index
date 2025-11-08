;; Hail Trigger Payouts Contract
;; Payouts by MESH exceedance over insured polygons

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-invalid-data (err u301))
(define-constant err-not-found (err u302))
(define-constant err-already-processed (err u303))
(define-constant err-insufficient-funds (err u304))
(define-constant err-policy-inactive (err u305))
(define-constant err-threshold-not-met (err u306))
(define-constant err-unauthorized (err u307))

;; Severity tier thresholds (MESH in mm)
(define-constant tier-1-threshold u25)  ;; 25mm - Minor damage
(define-constant tier-2-threshold u50)  ;; 50mm - Moderate damage  
(define-constant tier-3-threshold u75)  ;; 75mm - Severe damage
(define-constant tier-4-threshold u100) ;; 100mm - Catastrophic damage

;; Payout multipliers (percentage of coverage)
(define-constant tier-1-payout u20)  ;; 20%
(define-constant tier-2-payout u40)  ;; 40%
(define-constant tier-3-payout u70)  ;; 70%
(define-constant tier-4-payout u100) ;; 100%

;; Data Variables
(define-data-var claim-count uint u0)
(define-data-var total-payouts uint u0)
(define-data-var reserve-balance uint u0)
(define-data-var system-enabled bool true)
(define-data-var processing-fee-percent uint u5) ;; 5% processing fee

;; Data Maps

;; Claim records
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    field-id: uint,
    claimant: principal,
    observation-id: uint,
    mesh-value: uint,
    payout-tier: uint,
    payout-amount: uint,
    filed-at: uint,
    processed: bool,
    approved: bool,
    paid-at: uint
  }
)

;; Track claims per policy to prevent duplicates
(define-map policy-claims
  { policy-id: uint, observation-id: uint }
  { claim-id: uint, processed: bool }
)

;; Event trigger history
(define-map event-triggers
  { trigger-id: uint }
  {
    observation-id: uint,
    mesh-value: uint,
    latitude: int,
    longitude: int,
    affected-fields: (list 20 uint),
    timestamp: uint,
    processed: bool
  }
)

;; Premium pool tracking
(define-map premium-contributions
  { policy-id: uint }
  { amount: uint, contributed-at: uint }
)

;; Payout statistics per policy
(define-map policy-payout-stats
  { policy-id: uint }
  { 
    total-claims: uint,
    total-payouts: uint,
    last-claim-date: uint
  }
)

;; Read-only functions

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-claim-count)
  (var-get claim-count)
)

(define-read-only (get-total-payouts)
  (var-get total-payouts)
)

(define-read-only (get-reserve-balance)
  (var-get reserve-balance)
)

(define-read-only (is-system-enabled)
  (var-get system-enabled)
)

(define-read-only (get-processing-fee-percent)
  (var-get processing-fee-percent)
)

(define-read-only (get-policy-claim (policy-id uint) (observation-id uint))
  (map-get? policy-claims { policy-id: policy-id, observation-id: observation-id })
)

(define-read-only (get-event-trigger (trigger-id uint))
  (map-get? event-triggers { trigger-id: trigger-id })
)

(define-read-only (get-premium-contribution (policy-id uint))
  (map-get? premium-contributions { policy-id: policy-id })
)

(define-read-only (get-policy-stats (policy-id uint))
  (map-get? policy-payout-stats { policy-id: policy-id })
)

;; Calculate payout tier based on MESH value
(define-read-only (calculate-payout-tier (mesh-value uint))
  (if (>= mesh-value tier-4-threshold)
    (ok { tier: u4, multiplier: tier-4-payout })
    (if (>= mesh-value tier-3-threshold)
      (ok { tier: u3, multiplier: tier-3-payout })
      (if (>= mesh-value tier-2-threshold)
        (ok { tier: u2, multiplier: tier-2-payout })
        (if (>= mesh-value tier-1-threshold)
          (ok { tier: u1, multiplier: tier-1-payout })
          (err err-threshold-not-met)
        )
      )
    )
  )
)

;; Calculate actual payout amount
(define-read-only (calculate-payout-amount (coverage-amount uint) (mesh-value uint))
  (match (calculate-payout-tier mesh-value)
    tier-info
      (let
        (
          (base-payout (/ (* coverage-amount (get multiplier tier-info)) u100))
          (fee (/ (* base-payout (var-get processing-fee-percent)) u100))
        )
        (ok (- base-payout fee))
      )
    error (err error)
  )
)

;; Check if field intersects with observation location (simplified)
(define-read-only (check-field-intersection 
    (field-lat int)
    (field-lon int)
    (obs-lat int)
    (obs-lon int)
    (radius int)
  )
  (let
    (
      (lat-diff (if (> field-lat obs-lat) (- field-lat obs-lat) (- obs-lat field-lat)))
      (lon-diff (if (> field-lon obs-lon) (- field-lon obs-lon) (- obs-lon field-lon)))
    )
    ;; Simplified distance check
    (ok (and (<= lat-diff radius) (<= lon-diff radius)))
  )
)

;; Public functions

;; File a claim for hail damage
(define-public (file-claim
    (policy-id uint)
    (field-id uint)
    (observation-id uint)
    (mesh-value uint)
    (coverage-amount uint)
  )
  (let
    (
      (claim-id (+ (var-get claim-count) u1))
      (tier-result (unwrap! (calculate-payout-tier mesh-value) err-threshold-not-met))
      (payout (unwrap! (calculate-payout-amount coverage-amount mesh-value) err-invalid-data))
    )
    (asserts! (var-get system-enabled) err-invalid-data)
    (asserts! (>= (var-get reserve-balance) payout) err-insufficient-funds)
    
    ;; Ensure claim hasn't been filed for this observation
    (asserts! (is-none (get-policy-claim policy-id observation-id)) err-already-processed)
    
    ;; Create claim record
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        field-id: field-id,
        claimant: tx-sender,
        observation-id: observation-id,
        mesh-value: mesh-value,
        payout-tier: (get tier tier-result),
        payout-amount: payout,
        filed-at: stacks-block-height,
        processed: false,
        approved: false,
        paid-at: u0
      }
    )
    
    ;; Track claim for this policy/observation combination
    (map-set policy-claims
      { policy-id: policy-id, observation-id: observation-id }
      { claim-id: claim-id, processed: false }
    )
    
    (var-set claim-count claim-id)
    (ok claim-id)
  )
)

;; Approve and process claim payout (owner only)
(define-public (approve-claim (claim-id uint))
  (let
    (
      (claim-data (unwrap! (get-claim claim-id) err-not-found))
      (payout-amount (get payout-amount claim-data))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get processed claim-data)) err-already-processed)
    (asserts! (>= (var-get reserve-balance) payout-amount) err-insufficient-funds)
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim-data {
        processed: true,
        approved: true,
        paid-at: stacks-block-height
      })
    )
    
    ;; Update policy claim status
    (map-set policy-claims
      { policy-id: (get policy-id claim-data), observation-id: (get observation-id claim-data) }
      { claim-id: claim-id, processed: true }
    )
    
    ;; Update statistics
    (match (get-policy-stats (get policy-id claim-data))
      existing-stats
        (map-set policy-payout-stats
          { policy-id: (get policy-id claim-data) }
          {
            total-claims: (+ (get total-claims existing-stats) u1),
            total-payouts: (+ (get total-payouts existing-stats) payout-amount),
            last-claim-date: stacks-block-height
          }
        )
      (map-set policy-payout-stats
        { policy-id: (get policy-id claim-data) }
        {
          total-claims: u1,
          total-payouts: payout-amount,
          last-claim-date: stacks-block-height
        }
      )
    )
    
    ;; Update reserve balance and total payouts
    (var-set reserve-balance (- (var-get reserve-balance) payout-amount))
    (var-set total-payouts (+ (var-get total-payouts) payout-amount))
    
    (ok payout-amount)
  )
)

;; Reject a claim (owner only)
(define-public (reject-claim (claim-id uint))
  (let
    (
      (claim-data (unwrap! (get-claim claim-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get processed claim-data)) err-already-processed)
    
    (ok (map-set claims
      { claim-id: claim-id }
      (merge claim-data {
        processed: true,
        approved: false
      })
    ))
  )
)

;; Add funds to reserve pool
(define-public (add-to-reserve (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-data)
    (var-set reserve-balance (+ (var-get reserve-balance) amount))
    (ok (var-get reserve-balance))
  )
)

;; Record premium contribution
(define-public (record-premium (policy-id uint) (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-data)
    
    (map-set premium-contributions
      { policy-id: policy-id }
      { amount: amount, contributed-at: stacks-block-height }
    )
    
    ;; Add to reserve
    (var-set reserve-balance (+ (var-get reserve-balance) amount))
    (ok true)
  )
)

;; Update processing fee (owner only)
(define-public (set-processing-fee (new-fee-percent uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-percent u20) err-invalid-data) ;; Max 20% fee
    (var-set processing-fee-percent new-fee-percent)
    (ok new-fee-percent)
  )
)

;; Toggle system enabled (owner only)
(define-public (toggle-system (enabled bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set system-enabled enabled)
    (ok enabled)
  )
)

;; Withdraw from reserve (owner only - for rebalancing)
(define-public (withdraw-reserve (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get reserve-balance)) err-insufficient-funds)
    (var-set reserve-balance (- (var-get reserve-balance) amount))
    (ok (var-get reserve-balance))
  )
)

;; title: hail-trigger-payouts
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

