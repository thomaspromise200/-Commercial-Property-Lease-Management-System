;; CAM Charges Contract
;; Handles common area maintenance charge allocation and reconciliation

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u500))
(define-constant ERR-INVALID-INPUT (err u501))
(define-constant ERR-EXPENSE-NOT-FOUND (err u502))
(define-constant ERR-ALLOCATION-EXISTS (err u503))
(define-constant ERR-INSUFFICIENT-DATA (err u504))

;; Data Variables
(define-data-var next-expense-id uint u1)
(define-data-var property-manager principal tx-sender)

;; Data Maps
(define-map cam-expenses
  { expense-id: uint }
  {
    property-id: uint,
    expense-type: (string-ascii 50),
    total-amount: uint,
    expense-date: uint,
    description: (string-ascii 200),
    allocated: bool,
    created-at: uint
  }
)

(define-map expense-allocations
  { expense-id: uint, lease-id: uint }
  {
    tenant: principal,
    allocated-amount: uint,
    square-footage: uint,
    allocation-percentage: uint,
    paid: bool,
    payment-date: (optional uint)
  }
)

(define-map monthly-cam-summary
  { property-id: uint, year: uint, month: uint }
  {
    total-expenses: uint,
    total-allocated: uint,
    tenant-count: uint,
    reconciliation-complete: bool
  }
)

(define-map tenant-cam-balances
  { tenant: principal, property-id: uint }
  {
    current-balance: uint,
    ytd-charges: uint,
    ytd-payments: uint
  }
)

;; Read-only functions
(define-read-only (get-cam-expense (expense-id uint))
  (map-get? cam-expenses { expense-id: expense-id })
)

(define-read-only (get-expense-allocation (expense-id uint) (lease-id uint))
  (map-get? expense-allocations { expense-id: expense-id, lease-id: lease-id })
)

(define-read-only (get-monthly-summary (property-id uint) (year uint) (month uint))
  (map-get? monthly-cam-summary { property-id: property-id, year: year, month: month })
)

(define-read-only (get-tenant-cam-balance (tenant principal) (property-id uint))
  (default-to { current-balance: u0, ytd-charges: u0, ytd-payments: u0 }
    (map-get? tenant-cam-balances { tenant: tenant, property-id: property-id }))
)

(define-read-only (get-next-expense-id)
  (var-get next-expense-id)
)

(define-read-only (calculate-allocation-percentage (tenant-sqft uint) (total-sqft uint))
  (if (> total-sqft u0)
    (ok (/ (* tenant-sqft u10000) total-sqft)) ;; Basis points for precision
    ERR-INVALID-INPUT)
)

;; Public functions
(define-public (set-property-manager (new-manager principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set property-manager new-manager)
    (ok true)
  )
)

(define-public (record-cam-expense
  (property-id uint)
  (expense-type (string-ascii 50))
  (total-amount uint)
  (description (string-ascii 200)))

  (let ((expense-id (var-get next-expense-id)))
    (asserts! (is-eq tx-sender (var-get property-manager)) ERR-NOT-AUTHORIZED)
    (asserts! (> total-amount u0) ERR-INVALID-INPUT)
    (asserts! (> (len expense-type) u0) ERR-INVALID-INPUT)

    ;; Record expense
    (map-set cam-expenses
      { expense-id: expense-id }
      {
        property-id: property-id,
        expense-type: expense-type,
        total-amount: total-amount,
        expense-date: block-height,
        description: description,
        allocated: false,
        created-at: block-height
      }
    )

    ;; Increment expense ID
    (var-set next-expense-id (+ expense-id u1))

    (ok expense-id)
  )
)

(define-public (allocate-expense
  (expense-id uint)
  (lease-id uint)
  (tenant principal)
  (tenant-sqft uint)
  (total-property-sqft uint))

  (match (get-cam-expense expense-id)
    expense-data
    (begin
      (asserts! (is-eq tx-sender (var-get property-manager)) ERR-NOT-AUTHORIZED)
      (asserts! (> tenant-sqft u0) ERR-INVALID-INPUT)
      (asserts! (> total-property-sqft u0) ERR-INVALID-INPUT)
      (asserts! (<= tenant-sqft total-property-sqft) ERR-INVALID-INPUT)

      (let ((allocation-pct (unwrap! (calculate-allocation-percentage tenant-sqft total-property-sqft) ERR-INVALID-INPUT))
            (allocated-amount (/ (* (get total-amount expense-data) allocation-pct) u10000)))

        ;; Create allocation
        (map-set expense-allocations
          { expense-id: expense-id, lease-id: lease-id }
          {
            tenant: tenant,
            allocated-amount: allocated-amount,
            square-footage: tenant-sqft,
            allocation-percentage: allocation-pct,
            paid: false,
            payment-date: none
          }
        )

        ;; Update tenant balance
        (let ((current-balance (get-tenant-cam-balance tenant (get property-id expense-data))))
          (map-set tenant-cam-balances
            { tenant: tenant, property-id: (get property-id expense-data) }
            (merge current-balance {
              current-balance: (+ (get current-balance current-balance) allocated-amount),
              ytd-charges: (+ (get ytd-charges current-balance) allocated-amount)
            })
          )
        )

        (ok allocated-amount)
      )
    )
    ERR-EXPENSE-NOT-FOUND
  )
)

(define-public (process-cam-payment (expense-id uint) (lease-id uint) (payment-amount uint))
  (match (get-expense-allocation expense-id lease-id)
    allocation-data
    (begin
      (asserts! (is-eq tx-sender (get tenant allocation-data)) ERR-NOT-AUTHORIZED)
      (asserts! (>= payment-amount (get allocated-amount allocation-data)) ERR-INVALID-INPUT)
      (asserts! (not (get paid allocation-data)) ERR-INVALID-INPUT)

      ;; Mark allocation as paid
      (map-set expense-allocations
        { expense-id: expense-id, lease-id: lease-id }
        (merge allocation-data {
          paid: true,
          payment-date: (some block-height)
        })
      )

      ;; Update tenant balance
      (match (get-cam-expense expense-id)
        expense-data
        (let ((current-balance (get-tenant-cam-balance (get tenant allocation-data) (get property-id expense-data))))
          (map-set tenant-cam-balances
            { tenant: (get tenant allocation-data), property-id: (get property-id expense-data) }
            (merge current-balance {
              current-balance: (- (get current-balance current-balance) (get allocated-amount allocation-data)),
              ytd-payments: (+ (get ytd-payments current-balance) payment-amount)
            })
          )
          (ok true))
        ERR-EXPENSE-NOT-FOUND)
    )
    ERR-EXPENSE-NOT-FOUND
  )
)

(define-public (reconcile-monthly-cam
  (property-id uint)
  (year uint)
  (month uint)
  (total-expenses uint)
  (total-allocated uint)
  (tenant-count uint))

  (begin
    (asserts! (is-eq tx-sender (var-get property-manager)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= month u1) (<= month u12)) ERR-INVALID-INPUT)
    (asserts! (> year u2020) ERR-INVALID-INPUT)

    (map-set monthly-cam-summary
      { property-id: property-id, year: year, month: month }
      {
        total-expenses: total-expenses,
        total-allocated: total-allocated,
        tenant-count: tenant-count,
        reconciliation-complete: true
      }
    )

    (ok true)
  )
)

(define-public (bulk-allocate-expenses
  (expense-ids (list 10 uint))
  (property-id uint)
  (total-property-sqft uint))

  (begin
    (asserts! (is-eq tx-sender (var-get property-manager)) ERR-NOT-AUTHORIZED)
    (asserts! (> total-property-sqft u0) ERR-INVALID-INPUT)

    (fold process-bulk-allocation expense-ids (ok (list)))
  )
)

(define-public (adjust-cam-balance (tenant principal) (property-id uint) (adjustment-amount int))
  (begin
    (asserts! (is-eq tx-sender (var-get property-manager)) ERR-NOT-AUTHORIZED)

    (let ((current-balance (get-tenant-cam-balance tenant property-id))
          (new-balance (if (>= adjustment-amount 0)
                        (+ (get current-balance current-balance) (to-uint adjustment-amount))
                        (if (>= (get current-balance current-balance) (to-uint (- adjustment-amount)))
                          (- (get current-balance current-balance) (to-uint (- adjustment-amount)))
                          u0))))

      (map-set tenant-cam-balances
        { tenant: tenant, property-id: property-id }
        (merge current-balance { current-balance: new-balance })
      )

      (ok new-balance)
    )
  )
)

;; Private functions
(define-private (process-bulk-allocation (expense-id uint) (acc (response (list 10 uint) uint)))
  (match acc
    success-list
    (match (get-cam-expense expense-id)
      expense-data
      (begin
        ;; Mark expense as allocated
        (map-set cam-expenses
          { expense-id: expense-id }
          (merge expense-data { allocated: true })
        )
        (ok (unwrap-panic (as-max-len? (append success-list expense-id) u10))))
      acc)
    error-val
    acc
  )
)
