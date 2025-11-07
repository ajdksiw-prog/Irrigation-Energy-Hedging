;; Energy Index Oracle Contract
;; Manages locational electricity price data integration for hedging contracts

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-invalid-price (err u102))
(define-constant err-price-exists (err u103))
(define-constant err-no-price-data (err u104))
(define-constant err-invalid-timestamp (err u105))
(define-constant err-oracle-exists (err u106))
(define-constant err-oracle-not-found (err u107))
(define-constant err-insufficient-data (err u108))

;; Data Variables
(define-data-var minimum-oracle-count uint u3)
(define-data-var price-validity-period uint u144) ;; blocks (~24 hours)
(define-data-var max-price-deviation uint u50) ;; 50% max deviation

;; Data Maps
(define-map authorized-oracles principal bool)
(define-map price-submissions 
  { oracle: principal, timestamp: uint, location: (string-ascii 32) }
  { price: uint, submission-block: uint })
(define-map aggregated-prices
  { timestamp: uint, location: (string-ascii 32) }
  { price: uint, submission-count: uint, stacks-block-height: uint })
(define-map oracle-metadata
  principal
  { name: (string-ascii 64), active: bool, submission-count: uint })
(define-map historical-prices
  { date: uint, location: (string-ascii 32) }
  { min-price: uint, max-price: uint, avg-price: uint, sample-count: uint })

;; Authorization Functions
(define-public (add-oracle (oracle principal) (oracle-name (string-ascii 64)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? oracle-metadata oracle)) err-oracle-exists)
    (map-set oracle-metadata oracle {
      name: oracle-name,
      active: true,
      submission-count: u0
    })
    (map-set authorized-oracles oracle true)
    (ok true)))

(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? oracle-metadata oracle)) err-oracle-not-found)
    (map-set authorized-oracles oracle false)
    (match (map-get? oracle-metadata oracle)
      metadata (ok (map-set oracle-metadata oracle (merge metadata { active: false })))
      err-oracle-not-found)))

(define-public (update-minimum-oracle-count (new-count uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set minimum-oracle-count new-count))))

(define-public (update-validity-period (new-period uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set price-validity-period new-period))))

;; Price Submission Functions
(define-public (submit-price (price uint) (timestamp uint) (location (string-ascii 32)))
  (let (
    (is-authorized (default-to false (map-get? authorized-oracles tx-sender)))
    (current-block stacks-block-height))
    (asserts! is-authorized err-unauthorized)
    (asserts! (> price u0) err-invalid-price)
    (asserts! (<= timestamp current-block) err-invalid-timestamp)
    
    ;; Record individual submission
    (map-set price-submissions
      { oracle: tx-sender, timestamp: timestamp, location: location }
      { price: price, submission-block: current-block })
    
    ;; Update oracle metadata
    (match (map-get? oracle-metadata tx-sender)
      metadata (map-set oracle-metadata tx-sender 
        (merge metadata { submission-count: (+ (get submission-count metadata) u1) }))
      false)
    
    ;; Update aggregated price
    (update-aggregated-price price timestamp location)))

(define-private (update-aggregated-price (price uint) (timestamp uint) (location (string-ascii 32)))
  (let (
    (existing-data (map-get? aggregated-prices { timestamp: timestamp, location: location }))
    (current-block stacks-block-height))
    (match existing-data
      data
      (let (
        (current-total (* (get price data) (get submission-count data)))
        (new-count (+ (get submission-count data) u1))
        (new-total (+ current-total price))
        (new-avg (/ new-total new-count)))
        (ok (map-set aggregated-prices
          { timestamp: timestamp, location: location }
          { price: new-avg, submission-count: new-count, stacks-block-height: current-block })))
      ;; First submission for this timestamp/location
      (ok (map-set aggregated-prices
        { timestamp: timestamp, location: location }
        { price: price, submission-count: u1, stacks-block-height: current-block })))))

;; Price Retrieval Functions
(define-read-only (get-current-price (location (string-ascii 32)))
  (let (
    (current-time stacks-block-height)
    (price-data (map-get? aggregated-prices { timestamp: current-time, location: location })))
    (match price-data
      data
      (if (>= (get submission-count data) (var-get minimum-oracle-count))
        (ok (get price data))
        err-insufficient-data)
      err-no-price-data)))

(define-read-only (get-price-at-timestamp (timestamp uint) (location (string-ascii 32)))
  (let (
    (price-data (map-get? aggregated-prices { timestamp: timestamp, location: location })))
    (match price-data
      data (ok (get price data))
      err-no-price-data)))

(define-read-only (get-price-details (timestamp uint) (location (string-ascii 32)))
  (ok (map-get? aggregated-prices { timestamp: timestamp, location: location })))

(define-read-only (get-oracle-submission 
  (oracle principal) (timestamp uint) (location (string-ascii 32)))
  (ok (map-get? price-submissions { oracle: oracle, timestamp: timestamp, location: location })))

;; Historical Data Functions
(define-public (record-daily-statistics (date uint) (location (string-ascii 32))
  (min-price uint) (max-price uint) (avg-price uint) (sample-count uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set historical-prices
      { date: date, location: location }
      { min-price: min-price, max-price: max-price, 
        avg-price: avg-price, sample-count: sample-count }))))

(define-read-only (get-historical-data (date uint) (location (string-ascii 32)))
  (ok (map-get? historical-prices { date: date, location: location })))

;; Validation Functions
(define-read-only (is-price-valid (timestamp uint) (location (string-ascii 32)))
  (let (
    (price-data (map-get? aggregated-prices { timestamp: timestamp, location: location }))
    (current-block stacks-block-height)
    (validity-period (var-get price-validity-period)))
    (match price-data
      data
      (and
        (>= (get submission-count data) (var-get minimum-oracle-count))
        (<= (- current-block (get stacks-block-height data)) validity-period))
      false)))

(define-read-only (is-oracle-authorized (oracle principal))
  (default-to false (map-get? authorized-oracles oracle)))

(define-read-only (get-oracle-info (oracle principal))
  (ok (map-get? oracle-metadata oracle)))

;; Configuration Getters
(define-read-only (get-minimum-oracle-count)
  (ok (var-get minimum-oracle-count)))

(define-read-only (get-validity-period)
  (ok (var-get price-validity-period)))

(define-read-only (get-max-deviation)
  (ok (var-get max-price-deviation)))

(define-read-only (get-contract-owner)
  (ok contract-owner))

;; title: energy-index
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

