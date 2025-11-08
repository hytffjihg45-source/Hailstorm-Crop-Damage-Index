;; Radar Severity Oracle Contract
;; Manages radar-derived hail metrics including MESH, POH, dual-pol signatures, and cell tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-data (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-not-found (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-timestamp (err u105))

;; Data Variables
(define-data-var oracle-enabled bool true)
(define-data-var min-mesh-threshold uint u25) ;; minimum MESH in mm
(define-data-var observation-count uint u0)

;; Data Maps

;; Store radar observations with unique IDs
(define-map radar-observations
  { observation-id: uint }
  {
    timestamp: uint,
    latitude: int,
    longitude: int,
    mesh-value: uint,  ;; Maximum Expected Size of Hail in mm
    poh-value: uint,   ;; Probability of Hail (0-100)
    dual-pol-signature: (string-ascii 50),
    cell-id: (string-ascii 20),
    reporter: principal,
    verified: bool
  }
)

;; Track cell movements over time
(define-map cell-tracking
  { cell-id: (string-ascii 20) }
  {
    first-observed: uint,
    last-observed: uint,
    max-mesh-recorded: uint,
    observation-count: uint,
    active: bool
  }
)

;; Authorized data reporters
(define-map authorized-reporters
  { reporter: principal }
  { authorized: bool, reports-submitted: uint }
)

;; Geographic grid for efficient querying (simplified grid system)
(define-map geographic-grid
  { grid-lat: int, grid-lon: int }
  { observation-ids: (list 50 uint), last-updated: uint }
)

;; Read-only functions

(define-read-only (get-observation (observation-id uint))
  (map-get? radar-observations { observation-id: observation-id })
)

(define-read-only (get-cell-info (cell-id (string-ascii 20)))
  (map-get? cell-tracking { cell-id: cell-id })
)

(define-read-only (is-reporter-authorized (reporter principal))
  (default-to false 
    (get authorized (map-get? authorized-reporters { reporter: reporter }))
  )
)

(define-read-only (get-observation-count)
  (var-get observation-count)
)

(define-read-only (get-min-mesh-threshold)
  (var-get min-mesh-threshold)
)

(define-read-only (is-oracle-enabled)
  (var-get oracle-enabled)
)

(define-read-only (get-reporter-stats (reporter principal))
  (map-get? authorized-reporters { reporter: reporter })
)

(define-read-only (get-grid-observations (grid-lat int) (grid-lon int))
  (map-get? geographic-grid { grid-lat: grid-lat, grid-lon: grid-lon })
)

;; Check if MESH exceeds threshold at location
(define-read-only (check-mesh-exceedance (observation-id uint) (threshold uint))
  (match (get-observation observation-id)
    observation (ok (>= (get mesh-value observation) threshold))
    (err err-not-found)
  )
)

;; Public functions

;; Submit a new radar observation
(define-public (submit-observation 
    (latitude int)
    (longitude int)
    (mesh-value uint)
    (poh-value uint)
    (dual-pol-signature (string-ascii 50))
    (cell-id (string-ascii 20))
    (timestamp uint)
  )
  (let
    (
      (observation-id (+ (var-get observation-count) u1))
      (grid-lat (/ latitude 100))  ;; Simplified grid calculation
      (grid-lon (/ longitude 100))
    )
    ;; Verify sender is authorized
    (asserts! (is-reporter-authorized tx-sender) err-unauthorized)
    (asserts! (var-get oracle-enabled) err-invalid-data)
    (asserts! (> timestamp u0) err-invalid-timestamp)
    (asserts! (<= poh-value u100) err-invalid-data)
    
    ;; Store observation
    (map-set radar-observations
      { observation-id: observation-id }
      {
        timestamp: timestamp,
        latitude: latitude,
        longitude: longitude,
        mesh-value: mesh-value,
        poh-value: poh-value,
        dual-pol-signature: dual-pol-signature,
        cell-id: cell-id,
        reporter: tx-sender,
        verified: false
      }
    )
    
    ;; Update cell tracking
    (match (map-get? cell-tracking { cell-id: cell-id })
      existing-cell
        (map-set cell-tracking
          { cell-id: cell-id }
          {
            first-observed: (get first-observed existing-cell),
            last-observed: timestamp,
            max-mesh-recorded: (if (> mesh-value (get max-mesh-recorded existing-cell))
                                   mesh-value
                                   (get max-mesh-recorded existing-cell)),
            observation-count: (+ (get observation-count existing-cell) u1),
            active: true
          }
        )
      (map-set cell-tracking
        { cell-id: cell-id }
        {
          first-observed: timestamp,
          last-observed: timestamp,
          max-mesh-recorded: mesh-value,
          observation-count: u1,
          active: true
        }
      )
    )
    
    ;; Update reporter stats
    (unwrap! (match (map-get? authorized-reporters { reporter: tx-sender })
      reporter-data
        (ok (map-set authorized-reporters
          { reporter: tx-sender }
          {
            authorized: true,
            reports-submitted: (+ (get reports-submitted reporter-data) u1)
          }
        ))
      (err err-unauthorized)
    ) err-unauthorized)
    
    ;; Increment observation count
    (var-set observation-count observation-id)
    
    (ok observation-id)
  )
)

;; Verify an observation (owner only)
(define-public (verify-observation (observation-id uint))
  (let
    (
      (observation (unwrap! (map-get? radar-observations { observation-id: observation-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set radar-observations
      { observation-id: observation-id }
      (merge observation { verified: true })
    )
    (ok true)
  )
)

;; Add authorized reporter
(define-public (add-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-reporters { reporter: reporter })) err-already-exists)
    (ok (map-set authorized-reporters
      { reporter: reporter }
      { authorized: true, reports-submitted: u0 }
    ))
  )
)

;; Remove authorized reporter
(define-public (remove-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-reporters
      { reporter: reporter }
      { authorized: false, reports-submitted: u0 }
    ))
  )
)

;; Deactivate a cell (mark as no longer active)
(define-public (deactivate-cell (cell-id (string-ascii 20)))
  (let
    (
      (cell-data (unwrap! (map-get? cell-tracking { cell-id: cell-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set cell-tracking
      { cell-id: cell-id }
      (merge cell-data { active: false })
    )
    (ok true)
  )
)

;; Update minimum MESH threshold
(define-public (set-min-mesh-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-mesh-threshold new-threshold)
    (ok true)
  )
)

;; Toggle oracle enabled status
(define-public (toggle-oracle (enabled bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-enabled enabled)
    (ok enabled)
  )
)

