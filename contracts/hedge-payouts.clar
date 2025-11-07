;; Hedge Payouts Contract
;; Cash-settled electricity price swaps

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-unauthorized (err u201))
(define-constant err-invalid-amount (err u202))
(define-constant err-contract-not-found (err u203))
(define-constant err-insufficient-collateral (err u206))
(define-constant err-already-settled (err u207))
(define-constant err-not-matured (err u208))

(define-data-var contract-nonce uint u0)
(define-data-var collateral-ratio uint u150)
(define-data-var fee-bps uint u10)
(define-data-var total-created uint u0)
(define-data-var total-settled uint u0)

(define-map contracts
  uint
  {
    hedger: principal,
    counterparty: principal,
    strike: uint,
    notional: uint,
    start: uint,
    maturity: uint,
    location: (string-ascii 32),
    status: (string-ascii 16),
    hedger-collateral: uint,
    counterparty-collateral: uint
  })

(define-map settlements
  uint
  { price: uint, block: uint, hedger-payout: uint, counterparty-payout: uint })

(define-map positions
  { user: principal, contract-id: uint }
  { role: (string-ascii 16), collateral: uint })

(define-map balances principal uint)

(define-public (create-contract
  (counterparty principal) (strike uint) (notional uint)
  (duration uint) (location (string-ascii 32)) (collateral uint))
  (let (
    (id (+ (var-get contract-nonce) u1))
    (block stacks-block-height)
    (maturity (+ block duration))
    (required (/ (* notional (var-get collateral-ratio)) u100))
    (balance (default-to u0 (map-get? balances tx-sender))))
    (asserts! (> strike u0) err-invalid-amount)
    (asserts! (> notional u0) err-invalid-amount)
    (asserts! (not (is-eq tx-sender counterparty)) err-unauthorized)
    (asserts! (>= collateral required) err-insufficient-collateral)
    (map-set contracts id {
      hedger: tx-sender, counterparty: counterparty,
      strike: strike, notional: notional,
      start: block, maturity: maturity,
      location: location, status: "pending",
      hedger-collateral: collateral, counterparty-collateral: u0 })
    (map-set balances tx-sender (+ balance collateral))
    (map-set positions { user: tx-sender, contract-id: id }
      { role: "hedger", collateral: collateral })
    (var-set contract-nonce id)
    (var-set total-created (+ (var-get total-created) u1))
    (ok id)))

(define-public (accept-contract (id uint) (collateral uint))
  (let (
    (contract (unwrap! (map-get? contracts id) err-contract-not-found))
    (required (/ (* (get notional contract) (var-get collateral-ratio)) u100))
    (balance (default-to u0 (map-get? balances tx-sender))))
    (asserts! (is-eq tx-sender (get counterparty contract)) err-unauthorized)
    (asserts! (is-eq (get status contract) "pending") err-already-settled)
    (asserts! (>= collateral required) err-insufficient-collateral)
    (map-set balances tx-sender (+ balance collateral))
    (map-set contracts id
      (merge contract { status: "active", counterparty-collateral: collateral }))
    (map-set positions { user: tx-sender, contract-id: id }
      { role: "counterparty", collateral: collateral })
    (ok true)))

(define-public (settle (id uint) (price uint))
  (let (
    (contract (unwrap! (map-get? contracts id) err-contract-not-found))
    (strike (get strike contract))
    (notional (get notional contract))
    (diff (if (> price strike) (- price strike) u0))
    (payout (/ (* diff notional) u100))
    (fee (/ (* payout (var-get fee-bps)) u10000))
    (net (- payout fee))
    (hedger-total (+ (get hedger-collateral contract) net))
    (counter-total (- (get counterparty-collateral contract) net))
    (h-bal (default-to u0 (map-get? balances (get hedger contract))))
    (c-bal (default-to u0 (map-get? balances (get counterparty contract)))))
    (asserts! (is-eq (get status contract) "active") err-not-matured)
    (asserts! (>= stacks-block-height (get maturity contract)) err-not-matured)
    (asserts! (> price u0) err-invalid-amount)
    (map-set settlements id {
      price: price, block: stacks-block-height,
      hedger-payout: hedger-total, counterparty-payout: counter-total })
    (map-set contracts id (merge contract { status: "settled" }))
    (asserts! (>= h-bal hedger-total) err-insufficient-collateral)
    (map-set balances (get hedger contract) (- h-bal hedger-total))
    (asserts! (>= c-bal counter-total) err-insufficient-collateral)
    (map-set balances (get counterparty contract) (- c-bal counter-total))
    (var-set total-settled (+ (var-get total-settled) notional))
    (ok true)))

(define-public (deposit (amount uint))
  (let ((balance (default-to u0 (map-get? balances tx-sender))))
    (asserts! (> amount u0) err-invalid-amount)
    (map-set balances tx-sender (+ balance amount))
    (ok true)))

(define-public (withdraw (amount uint))
  (let ((balance (default-to u0 (map-get? balances tx-sender))))
    (asserts! (>= balance amount) err-insufficient-collateral)
    (map-set balances tx-sender (- balance amount))
    (ok true)))

(define-read-only (get-contract (id uint))
  (ok (map-get? contracts id)))

(define-read-only (get-settlement (id uint))
  (ok (map-get? settlements id)))

(define-read-only (get-position (user principal) (id uint))
  (ok (map-get? positions { user: user, contract-id: id })))

(define-read-only (get-balance (user principal))
  (ok (default-to u0 (map-get? balances user))))

(define-read-only (get-stats)
  (ok { created: (var-get total-created), settled: (var-get total-settled) }))

(define-public (set-collateral-ratio (ratio uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set collateral-ratio ratio))))

(define-public (set-fee (fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set fee-bps fee))))