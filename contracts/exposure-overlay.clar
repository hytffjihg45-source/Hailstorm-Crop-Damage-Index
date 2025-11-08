;; Exposure Overlay Contract
;; Field boundaries and crop phenology weighting for parametric insurance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-data (err u201))
(define-constant err-not-found (err u202))
(define-constant err-already-exists (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-inactive-policy (err u205))
(define-constant err-invalid-coordinates (err u206))

;; Crop growth stages
(define-constant stage-emergence u1)
(define-constant stage-vegetative u2)
(define-constant stage-reproductive u3)
(define-constant stage-maturity u4)
(define-constant stage-harvest u5)

;; Data Variables
(define-data-var field-count uint u0)
(define-data-var policy-count uint u0)
(define-data-var system-enabled bool true)

;; Data Maps

;; Field boundary definitions
(define-map field-boundaries
  { field-id: uint }
  {
    owner: principal,
    field-name: (string-ascii 50),
    center-latitude: int,
    center-longitude: int,
    area-hectares: uint,
    boundary-points: (string-ascii 500),  ;; Simplified WKT representation
    registered-date: uint,
    active: bool
  }
)

;; Crop information per field
(define-map field-crops
  { field-id: uint }
  {
    crop-type: (string-ascii 30),
    planting-date: uint,
    expected-harvest-date: uint,
    current-growth-stage: uint,
    phenology-weight: uint,  ;; 0-100 vulnerability score
    last-updated: uint
  }
)

;; Insurance policies tied to fields
(define-map insurance-policies
  { policy-id: uint }
  {
    field-id: uint,
    policyholder: principal,
    coverage-start: uint,
    coverage-end: uint,
    coverage-amount: uint,
    premium-paid: uint,
    active: bool,
    created-at: uint
  }
)

;; Field to policy mapping (one field can have one active policy)
(define-map field-to-policy
  { field-id: uint }
  { policy-id: uint, active: bool }
)

;; Crop vulnerability factors by growth stage
(define-map crop-vulnerability
  { crop-type: (string-ascii 30), growth-stage: uint }
  { vulnerability-factor: uint }  ;; 0-100
)

;; Read-only functions

(define-read-only (get-field (field-id uint))
  (map-get? field-boundaries { field-id: field-id })
)

(define-read-only (get-field-crop (field-id uint))
  (map-get? field-crops { field-id: field-id })
)

(define-read-only (get-policy (policy-id uint))
  (map-get? insurance-policies { policy-id: policy-id })
)

(define-read-only (get-field-policy (field-id uint))
  (map-get? field-to-policy { field-id: field-id })
)

(define-read-only (get-field-count)
  (var-get field-count)
)

(define-read-only (get-policy-count)
  (var-get policy-count)
)

(define-read-only (is-system-enabled)
  (var-get system-enabled)
)

(define-read-only (get-crop-vulnerability-factor (crop-type (string-ascii 30)) (growth-stage uint))
  (map-get? crop-vulnerability { crop-type: crop-type, growth-stage: growth-stage })
)

;; Check if policy is active for given timestamp
(define-read-only (is-policy-active (policy-id uint) (timestamp uint))
  (match (get-policy policy-id)
    policy
      (ok (and 
            (get active policy)
            (>= timestamp (get coverage-start policy))
            (<= timestamp (get coverage-end policy))
          ))
    (err err-not-found)
  )
)

;; Calculate current phenology weight based on crop and stage
(define-read-only (calculate-phenology-weight (field-id uint))
  (match (get-field-crop field-id)
    crop-data
      (match (get-crop-vulnerability-factor 
               (get crop-type crop-data) 
               (get current-growth-stage crop-data))
        vuln-data (ok (get vulnerability-factor vuln-data))
        (ok u50)  ;; Default 50% vulnerability if not defined
      )
    (err err-not-found)
  )
)

;; Public functions

;; Register a new field
(define-public (register-field
    (field-name (string-ascii 50))
    (center-latitude int)
    (center-longitude int)
    (area-hectares uint)
    (boundary-points (string-ascii 500))
  )
  (let
    (
      (field-id (+ (var-get field-count) u1))
      (current-time stacks-block-height)
    )
    (asserts! (var-get system-enabled) err-inactive-policy)
    (asserts! (> area-hectares u0) err-invalid-data)
    (asserts! (and (not (is-eq center-latitude 0)) (not (is-eq center-longitude 0))) err-invalid-coordinates)
    
    (map-set field-boundaries
      { field-id: field-id }
      {
        owner: tx-sender,
        field-name: field-name,
        center-latitude: center-latitude,
        center-longitude: center-longitude,
        area-hectares: area-hectares,
        boundary-points: boundary-points,
        registered-date: current-time,
        active: true
      }
    )
    
    (var-set field-count field-id)
    (ok field-id)
  )
)

;; Set crop information for a field
(define-public (set-field-crop
    (field-id uint)
    (crop-type (string-ascii 30))
    (planting-date uint)
    (expected-harvest-date uint)
    (current-growth-stage uint)
  )
  (let
    (
      (field (unwrap! (get-field field-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner field)) err-unauthorized)
    (asserts! (get active field) err-inactive-policy)
    (asserts! (< planting-date expected-harvest-date) err-invalid-data)
    (asserts! (and (>= current-growth-stage u1) (<= current-growth-stage u5)) err-invalid-data)
    
    (ok (map-set field-crops
      { field-id: field-id }
      {
        crop-type: crop-type,
        planting-date: planting-date,
        expected-harvest-date: expected-harvest-date,
        current-growth-stage: current-growth-stage,
        phenology-weight: u50,
        last-updated: stacks-block-height
      }
    ))
  )
)

;; Update growth stage
(define-public (update-growth-stage (field-id uint) (new-stage uint))
  (let
    (
      (field (unwrap! (get-field field-id) err-not-found))
      (crop-data (unwrap! (get-field-crop field-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner field)) err-unauthorized)
    (asserts! (and (>= new-stage u1) (<= new-stage u5)) err-invalid-data)
    
    (ok (map-set field-crops
      { field-id: field-id }
      (merge crop-data { 
        current-growth-stage: new-stage,
        last-updated: stacks-block-height
      })
    ))
  )
)

;; Create insurance policy for a field
(define-public (create-policy
    (field-id uint)
    (coverage-start uint)
    (coverage-end uint)
    (coverage-amount uint)
    (premium-paid uint)
  )
  (let
    (
      (policy-id (+ (var-get policy-count) u1))
      (field (unwrap! (get-field field-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner field)) err-unauthorized)
    (asserts! (get active field) err-inactive-policy)
    (asserts! (< coverage-start coverage-end) err-invalid-data)
    (asserts! (> coverage-amount u0) err-invalid-data)
    (asserts! (is-none (get-field-policy field-id)) err-already-exists)
    
    ;; Create policy
    (map-set insurance-policies
      { policy-id: policy-id }
      {
        field-id: field-id,
        policyholder: tx-sender,
        coverage-start: coverage-start,
        coverage-end: coverage-end,
        coverage-amount: coverage-amount,
        premium-paid: premium-paid,
        active: true,
        created-at: stacks-block-height
      }
    )
    
    ;; Link field to policy
    (map-set field-to-policy
      { field-id: field-id }
      { policy-id: policy-id, active: true }
    )
    
    (var-set policy-count policy-id)
    (ok policy-id)
  )
)

;; Deactivate a policy
(define-public (deactivate-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (get-policy policy-id) err-not-found))
    )
    (asserts! 
      (or 
        (is-eq tx-sender contract-owner)
        (is-eq tx-sender (get policyholder policy))
      )
      err-unauthorized
    )
    
    (ok (map-set insurance-policies
      { policy-id: policy-id }
      (merge policy { active: false })
    ))
  )
)

;; Set vulnerability factor for crop type and stage (owner only)
(define-public (set-crop-vulnerability 
    (crop-type (string-ascii 30))
    (growth-stage uint)
    (vulnerability-factor uint)
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= vulnerability-factor u100) err-invalid-data)
    (asserts! (and (>= growth-stage u1) (<= growth-stage u5)) err-invalid-data)
    
    (ok (map-set crop-vulnerability
      { crop-type: crop-type, growth-stage: growth-stage }
      { vulnerability-factor: vulnerability-factor }
    ))
  )
)

;; Deactivate a field (owner only)
(define-public (deactivate-field (field-id uint))
  (let
    (
      (field (unwrap! (get-field field-id) err-not-found))
    )
    (asserts! 
      (or 
        (is-eq tx-sender contract-owner)
        (is-eq tx-sender (get owner field))
      )
      err-unauthorized
    )
    
    (ok (map-set field-boundaries
      { field-id: field-id }
      (merge field { active: false })
    ))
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

;; title: exposure-overlay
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

