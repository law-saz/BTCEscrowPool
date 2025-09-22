
;; title: BTCEscrowPool
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool combining Bitcoin custody with Stacks escrow
;; description: A decentralized liquidity pool that enables cross-chain trading between Bitcoin and STX tokens with automated market making functionality

;; traits
;;

;; token definitions
;; Define the pool token that represents liquidity provider shares
(define-fungible-token pool-token)

;; constants
;;
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u103))
(define-constant ERR-SLIPPAGE-TOO-HIGH (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-POOL-NOT-INITIALIZED (err u106))
(define-constant ERR-POOL-ALREADY-INITIALIZED (err u107))
(define-constant ERR-ESCROW-NOT-FOUND (err u108))
(define-constant ERR-ESCROW-EXPIRED (err u109))
(define-constant ERR-ESCROW-ALREADY-COMPLETED (err u110))

;; Minimum liquidity to prevent division by zero
(define-constant MINIMUM-LIQUIDITY u1000)

;; Fee basis points (0.3% = 30 basis points)
(define-constant FEE-BASIS-POINTS u30)
(define-constant BASIS-POINTS-DENOMINATOR u10000)

;; data vars
;;
;; Pool reserves
(define-data-var stx-reserve uint u0)
(define-data-var btc-reserve uint u0)

;; Pool initialization flag
(define-data-var pool-initialized bool false)

;; Total liquidity tokens issued
(define-data-var total-liquidity uint u0)

;; Emergency pause flag
(define-data-var paused bool false)

;; Escrow counter for unique IDs
(define-data-var next-escrow-id uint u1)

;; data maps
;;
;; Track liquidity provider balances
(define-map liquidity-providers principal uint)

;; Bitcoin escrow records
(define-map bitcoin-escrows
  uint
  {
    btc-amount: uint,
    stx-amount: uint,
    depositor: principal,
    recipient: (optional principal),
    bitcoin-txid: (optional (buff 32)),
    expiry-block: uint,
    status: (string-ascii 20), ;; "pending", "completed", "expired", "cancelled"
    created-block: uint
  })

;; Track user escrow participation
(define-map user-escrows principal (list 50 uint))

;; public functions
;;

;; Initialize the liquidity pool with initial STX and BTC reserves
(define-public (initialize-pool (initial-stx uint) (initial-btc uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (not (var-get pool-initialized)) ERR-POOL-ALREADY-INITIALIZED)
    (asserts! (> initial-stx u0) ERR-INVALID-AMOUNT)
    (asserts! (> initial-btc u0) ERR-INVALID-AMOUNT)

    ;; Transfer initial STX to contract
    (try! (stx-transfer? initial-stx tx-sender (as-contract tx-sender)))

    ;; Set initial reserves
    (var-set stx-reserve initial-stx)
    (var-set btc-reserve initial-btc)

    ;; Mint initial liquidity tokens to owner (minus minimum liquidity)
    (let ((initial-liquidity (- (* initial-stx initial-btc) MINIMUM-LIQUIDITY)))
      (try! (ft-mint? pool-token initial-liquidity tx-sender))
      (var-set total-liquidity initial-liquidity)
      (map-set liquidity-providers tx-sender initial-liquidity)
    )

    (var-set pool-initialized true)
    (ok true)
  )
)

;; Add liquidity to the pool
(define-public (add-liquidity (stx-amount uint) (btc-amount uint) (min-liquidity uint))
  (let (
    (current-stx-reserve (var-get stx-reserve))
    (current-btc-reserve (var-get btc-reserve))
    (current-total-liquidity (var-get total-liquidity))
  )
    (asserts! (var-get pool-initialized) ERR-POOL-NOT-INITIALIZED)
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> stx-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> btc-amount u0) ERR-INVALID-AMOUNT)

    ;; Calculate liquidity tokens to mint
    (let (
      (liquidity-stx (/ (* stx-amount current-total-liquidity) current-stx-reserve))
      (liquidity-btc (/ (* btc-amount current-total-liquidity) current-btc-reserve))
      (liquidity-to-mint (if (< liquidity-stx liquidity-btc) liquidity-stx liquidity-btc))
    )
      (asserts! (>= liquidity-to-mint min-liquidity) ERR-SLIPPAGE-TOO-HIGH)

      ;; Transfer STX to contract
      (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

      ;; Update reserves
      (var-set stx-reserve (+ current-stx-reserve stx-amount))
      (var-set btc-reserve (+ current-btc-reserve btc-amount))

      ;; Mint liquidity tokens
      (try! (ft-mint? pool-token liquidity-to-mint tx-sender))
      (var-set total-liquidity (+ current-total-liquidity liquidity-to-mint))

      ;; Update provider balance
      (map-set liquidity-providers tx-sender
        (+ (default-to u0 (map-get? liquidity-providers tx-sender)) liquidity-to-mint))

      (ok liquidity-to-mint)
    )
  )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (liquidity-amount uint) (min-stx uint) (min-btc uint))
  (let (
    (current-stx-reserve (var-get stx-reserve))
    (current-btc-reserve (var-get btc-reserve))
    (current-total-liquidity (var-get total-liquidity))
    (user-liquidity (default-to u0 (map-get? liquidity-providers tx-sender)))
  )
    (asserts! (var-get pool-initialized) ERR-POOL-NOT-INITIALIZED)
    (asserts! (> liquidity-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= liquidity-amount user-liquidity) ERR-INSUFFICIENT-BALANCE)

    ;; Calculate STX and BTC to return
    (let (
      (stx-amount (/ (* liquidity-amount current-stx-reserve) current-total-liquidity))
      (btc-amount (/ (* liquidity-amount current-btc-reserve) current-total-liquidity))
    )
      (asserts! (>= stx-amount min-stx) ERR-SLIPPAGE-TOO-HIGH)
      (asserts! (>= btc-amount min-btc) ERR-SLIPPAGE-TOO-HIGH)

      ;; Burn liquidity tokens
      (try! (ft-burn? pool-token liquidity-amount tx-sender))
      (var-set total-liquidity (- current-total-liquidity liquidity-amount))

      ;; Update reserves
      (var-set stx-reserve (- current-stx-reserve stx-amount))
      (var-set btc-reserve (- current-btc-reserve btc-amount))

      ;; Transfer STX back to user
      (try! (as-contract (stx-transfer? stx-amount tx-sender tx-sender)))

      ;; Update provider balance
      (map-set liquidity-providers tx-sender (- user-liquidity liquidity-amount))

      (ok {stx-amount: stx-amount, btc-amount: btc-amount})
    )
  )
)

;; Create a Bitcoin escrow
(define-public (create-btc-escrow (btc-amount uint) (stx-amount uint) (expiry-blocks uint) (recipient (optional principal)))
  (let ((escrow-id (var-get next-escrow-id)))
    (asserts! (var-get pool-initialized) ERR-POOL-NOT-INITIALIZED)
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> btc-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> stx-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> expiry-blocks u0) ERR-INVALID-AMOUNT)

    ;; Transfer STX to escrow
    (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

    ;; Create escrow record
    (map-set bitcoin-escrows escrow-id {
      btc-amount: btc-amount,
      stx-amount: stx-amount,
      depositor: tx-sender,
      recipient: recipient,
      bitcoin-txid: none,
      expiry-block: (+ block-height expiry-blocks),
      status: "pending",
      created-block: block-height
    })

    ;; Update user escrows list
    (let ((current-escrows (default-to (list) (map-get? user-escrows tx-sender))))
      (map-set user-escrows tx-sender (unwrap! (as-max-len? (append current-escrows escrow-id) u50) ERR-INVALID-AMOUNT))
    )

    ;; Increment escrow counter
    (var-set next-escrow-id (+ escrow-id u1))

    (ok escrow-id)
  )
)

;; Complete a Bitcoin escrow with proof of Bitcoin transaction
(define-public (complete-btc-escrow (escrow-id uint) (bitcoin-txid (buff 32)))
  (let ((escrow (unwrap! (map-get? bitcoin-escrows escrow-id) ERR-ESCROW-NOT-FOUND)))
    (asserts! (< block-height (get expiry-block escrow)) ERR-ESCROW-EXPIRED)
    (asserts! (is-eq (get status escrow) "pending") ERR-ESCROW-ALREADY-COMPLETED)

    ;; In a real implementation, you would verify the Bitcoin transaction here
    ;; For now, we trust the caller and mark as completed

    ;; Update escrow status
    (map-set bitcoin-escrows escrow-id (merge escrow {
      status: "completed",
      bitcoin-txid: (some bitcoin-txid)
    }))

    ;; Transfer STX to recipient or back to depositor if no recipient specified
    (let ((recipient-address (default-to (get depositor escrow) (get recipient escrow))))
      (try! (as-contract (stx-transfer? (get stx-amount escrow) tx-sender recipient-address)))
    )

    (ok true)
  )
)

;; Cancel an expired escrow
(define-public (cancel-expired-escrow (escrow-id uint))
  (let ((escrow (unwrap! (map-get? bitcoin-escrows escrow-id) ERR-ESCROW-NOT-FOUND)))
    (asserts! (>= block-height (get expiry-block escrow)) ERR-ESCROW-NOT-FOUND)
    (asserts! (is-eq (get status escrow) "pending") ERR-ESCROW-ALREADY-COMPLETED)

    ;; Update escrow status
    (map-set bitcoin-escrows escrow-id (merge escrow {status: "expired"}))

    ;; Return STX to depositor
    (try! (as-contract (stx-transfer? (get stx-amount escrow) tx-sender (get depositor escrow))))

    (ok true)
  )
)

;; Emergency pause function (owner only)
(define-public (set-paused (pause bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (var-set paused pause)
    (ok true)
  )
)

;; read only functions
;;

;; Get current pool reserves
(define-read-only (get-reserves)
  {
    stx-reserve: (var-get stx-reserve),
    btc-reserve: (var-get btc-reserve),
    total-liquidity: (var-get total-liquidity)
  }
)

;; Get user liquidity balance
(define-read-only (get-user-liquidity (user principal))
  (default-to u0 (map-get? liquidity-providers user))
)

;; Get pool token balance
(define-read-only (get-pool-token-balance (user principal))
  (ft-get-balance pool-token user)
)

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
  (map-get? bitcoin-escrows escrow-id)
)

;; Get user escrows
(define-read-only (get-user-escrows (user principal))
  (default-to (list) (map-get? user-escrows user))
)

;; Calculate swap output amount (with fees)
(define-read-only (get-swap-output (input-amount uint) (input-reserve uint) (output-reserve uint))
  (let (
    (input-with-fee (- input-amount (/ (* input-amount FEE-BASIS-POINTS) BASIS-POINTS-DENOMINATOR)))
    (numerator (* input-with-fee output-reserve))
    (denominator (+ input-reserve input-with-fee))
  )
    (if (> denominator u0)
      (some (/ numerator denominator))
      none
    )
  )
)

;; Check if pool is initialized
(define-read-only (is-pool-initialized)
  (var-get pool-initialized)
)

;; Check if contract is paused
(define-read-only (is-paused)
  (var-get paused)
)

;; Get next escrow ID
(define-read-only (get-next-escrow-id)
  (var-get next-escrow-id)
)

;; private functions
;;

;; Helper function to calculate minimum of two values
(define-private (min (a uint) (b uint))
  (if (< a b) a b)
)

;; Helper function to calculate maximum of two values
(define-private (max (a uint) (b uint))
  (if (> a b) a b)
)
