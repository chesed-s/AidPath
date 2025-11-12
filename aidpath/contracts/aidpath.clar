;; Charity Donations Contract
;; A transparent charity donation platform with milestone tracking

;; <CHANGE> Renamed error constants to consistent error-* format
(define-constant error-charity-not-found (err u1700))
(define-constant error-not-authorized (err u1701))
(define-constant error-insufficient-funds (err u1702))
(define-constant error-campaign-ended (err u1703))
(define-constant error-invalid-amount (err u1704))
(define-constant error-milestone-not-found (err u1705))
(define-constant error-already-verified (err u1706))
(define-constant error-funds-locked (err u1707))

;; <CHANGE> Renamed status constants to descriptive format
(define-constant charity-status-active u0)
(define-constant charity-status-paused u1)
(define-constant charity-status-completed u2)
(define-constant charity-status-suspended u3)

(define-constant milestone-status-pending u0)
(define-constant milestone-status-verified u1)
(define-constant milestone-status-disputed u2)

;; <CHANGE> Renamed data variables for clarity
(define-data-var next-campaign-id uint u0)
(define-data-var contract-admin-address principal tx-sender)
(define-data-var platform-service-fee-rate uint u250) ;; 2.5% platform fee

;; <CHANGE> Renamed data maps to consistent registry format
(define-map campaign-registry
  { campaign-id: uint }
  {
    campaign-name: (string-utf8 100),
    campaign-description: (string-utf8 500),
    campaign-category: (string-utf8 50),
    campaign-organizer: principal,
    funding-goal: uint,
    current-raised: uint,
    deadline-block: uint,
    campaign-status: uint,
    registration-block: uint,
    is-verified: bool
  }
)

(define-map contributor-registry
  { campaign-id: uint, contributor: principal }
  {
    total-contributed-amount: uint,
    total-contribution-count: uint,
    last-contribution-block-height: uint,
    is-contribution-anonymous: bool
  }
)

(define-map contribution-history-log
  { campaign-id: uint, contribution-id: uint }
  {
    contributor: principal,
    transaction-amount: uint,
    transaction-block-height: uint,
    donor-message: (optional (string-utf8 200))
  }
)

(define-map milestone-registry
  { campaign-id: uint, milestone-id: uint }
  {
    milestone-description: (string-utf8 200),
    milestone-target-amount: uint,
    milestone-funding-required: uint,
    milestone-status: uint,
    milestone-proof-documentation: (optional (string-utf8 300)),
    milestone-verification-block-height: uint
  }
)

(define-map milestone-approval-registry
  { campaign-id: uint, milestone-id: uint, voter-address: principal }
  { approval-vote: bool, approval-block-height: uint }
)

(define-map disbursement-registry
  { campaign-id: uint }
  { total-amount-disbursed: uint, latest-disbursement-block-height: uint }
)

(define-map contribution-counter-registry
  { campaign-id: uint }
  { counter-value: uint }
)

;; Register a new charity
(define-public (register-charity
  (campaign-name (string-utf8 100))
  (campaign-description (string-utf8 500))
  (campaign-category (string-utf8 50))
  (funding-goal uint)
  (campaign-duration uint)
)
  (let
    (
      (campaign-id (+ (var-get next-campaign-id) u1))
      (deadline-block (+ block-height campaign-duration))
    )
    (asserts! (> funding-goal u0) error-invalid-amount)
    (asserts! (> campaign-duration u144) error-invalid-amount) ;; Minimum 1 day
    
    (map-set campaign-registry
      { campaign-id: campaign-id }
      {
        campaign-name: campaign-name,
        campaign-description: campaign-description,
        campaign-category: campaign-category,
        campaign-organizer: tx-sender,
        funding-goal: funding-goal,
        current-raised: u0,
        deadline-block: deadline-block,
        campaign-status: charity-status-active,
        registration-block: block-height,
        is-verified: false
      }
    )
    
    (map-set disbursement-registry
      { campaign-id: campaign-id }
      { total-amount-disbursed: u0, latest-disbursement-block-height: u0 }
    )
    
    (map-set contribution-counter-registry
      { campaign-id: campaign-id }
      { counter-value: u0 }
    )
    
    (var-set next-campaign-id campaign-id)
    (ok campaign-id)
  )
)

;; Make a donation
(define-public (donate 
  (campaign-id uint) 
  (transaction-amount uint) 
  (is-contribution-anonymous bool)
  (donor-message (optional (string-utf8 200)))
)
  (let
    (
      (campaign-info (unwrap! (map-get? campaign-registry { campaign-id: campaign-id }) error-charity-not-found))
      (prior-contribution (default-to 
        { total-contributed-amount: u0, total-contribution-count: u0, last-contribution-block-height: u0, is-contribution-anonymous: false }
        (map-get? contributor-registry { campaign-id: campaign-id, contributor: tx-sender })))
      (counter-info (unwrap! (map-get? contribution-counter-registry { campaign-id: campaign-id }) error-charity-not-found))
      (next-contribution-id (+ (get counter-value counter-info) u1))
    )
    (asserts! (> transaction-amount u0) error-invalid-amount)
    (asserts! (is-eq (get campaign-status campaign-info) charity-status-active) error-campaign-ended)
    (asserts! (<= block-height (get deadline-block campaign-info)) error-campaign-ended)
    (asserts! (>= (stx-get-balance tx-sender) transaction-amount) error-insufficient-funds)
    
    ;; Transfer donation to contract
    (try! (stx-transfer? transaction-amount tx-sender (as-contract tx-sender)))
    
    ;; Update charity raised amount
    (map-set campaign-registry
      { campaign-id: campaign-id }
      (merge campaign-info { current-raised: (+ (get current-raised campaign-info) transaction-amount) })
    )
    
    ;; Update donor's donation record
    (map-set contributor-registry
      { campaign-id: campaign-id, contributor: tx-sender }
      {
        total-contributed-amount: (+ (get total-contributed-amount prior-contribution) transaction-amount),
        total-contribution-count: (+ (get total-contribution-count prior-contribution) u1),
        last-contribution-block-height: block-height,
        is-contribution-anonymous: is-contribution-anonymous
      }
    )
    
    ;; Record donation history
    (map-set contribution-history-log
      { campaign-id: campaign-id, contribution-id: next-contribution-id }
      {
        contributor: tx-sender,
        transaction-amount: transaction-amount,
        transaction-block-height: block-height,
        donor-message: donor-message
      }
    )
    
    ;; Update donation counter
    (map-set contribution-counter-registry
      { campaign-id: campaign-id }
      { counter-value: next-contribution-id }
    )
    
    (ok transaction-amount)
  )
)

;; Add milestone to charity
(define-public (add-milestone
  (campaign-id uint)
  (milestone-id uint)
  (milestone-description (string-utf8 200))
  (milestone-funding-required uint)
)
  (let
    (
      (campaign-info (unwrap! (map-get? campaign-registry { campaign-id: campaign-id }) error-charity-not-found))
    )
    (asserts! (is-eq tx-sender (get campaign-organizer campaign-info)) error-not-authorized)
    (asserts! (> milestone-funding-required u0) error-invalid-amount)
    (asserts! (<= milestone-funding-required (get funding-goal campaign-info)) error-invalid-amount)
    
    (map-set milestone-registry
      { campaign-id: campaign-id, milestone-id: milestone-id }
      {
        milestone-description: milestone-description,
        milestone-target-amount: (get funding-goal campaign-info),
        milestone-funding-required: milestone-funding-required,
        milestone-status: milestone-status-pending,
        milestone-proof-documentation: none,
        milestone-verification-block-height: u0
      }
    )
    
    (ok true)
  )
)

;; Submit milestone evidence
(define-public (submit-milestone-evidence
  (campaign-id uint)
  (milestone-id uint)
  (milestone-proof-documentation (string-utf8 300))
)
  (let
    (
      (campaign-info (unwrap! (map-get? campaign-registry { campaign-id: campaign-id }) error-charity-not-found))
      (milestone-info (unwrap! (map-get? milestone-registry { campaign-id: campaign-id, milestone-id: milestone-id }) error-milestone-not-found))
    )
    (asserts! (is-eq tx-sender (get campaign-organizer campaign-info)) error-not-authorized)
    (asserts! (is-eq (get milestone-status milestone-info) milestone-status-pending) error-already-verified)
    (asserts! (>= (get current-raised campaign-info) (get milestone-funding-required milestone-info)) error-insufficient-funds)
    
    (map-set milestone-registry
      { campaign-id: campaign-id, milestone-id: milestone-id }
      (merge milestone-info { milestone-proof-documentation: (some milestone-proof-documentation) })
    )
    
    (ok true)
  )
)

;; Verify milestone (admin function)
(define-public (verify-milestone (campaign-id uint) (milestone-id uint))
  (let
    (
      (milestone-info (unwrap! (map-get? milestone-registry { campaign-id: campaign-id, milestone-id: milestone-id }) error-milestone-not-found))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin-address)) error-not-authorized)
    (asserts! (is-eq (get milestone-status milestone-info) milestone-status-pending) error-already-verified)
    (asserts! (is-some (get milestone-proof-documentation milestone-info)) error-milestone-not-found)
    
    (map-set milestone-registry
      { campaign-id: campaign-id, milestone-id: milestone-id }
      (merge milestone-info { 
        milestone-status: milestone-status-verified,
        milestone-verification-block-height: block-height
      })
    )
    
    (ok true)
  )
)

;; Withdraw funds (milestone-based)
(define-public (withdraw-funds (campaign-id uint) (milestone-id uint) (withdrawal-amount uint))
  (let
    (
      (campaign-info (unwrap! (map-get? campaign-registry { campaign-id: campaign-id }) error-charity-not-found))
      (milestone-info (unwrap! (map-get? milestone-registry { campaign-id: campaign-id, milestone-id: milestone-id }) error-milestone-not-found))
      (disbursement-info (unwrap! (map-get? disbursement-registry { campaign-id: campaign-id }) error-charity-not-found))
      (fee-amount (/ (* withdrawal-amount (var-get platform-service-fee-rate)) u10000))
      (net-amount (- withdrawal-amount fee-amount))
    )
    (asserts! (is-eq tx-sender (get campaign-organizer campaign-info)) error-not-authorized)
    (asserts! (is-eq (get milestone-status milestone-info) milestone-status-verified) error-funds-locked)
    (asserts! (> withdrawal-amount u0) error-invalid-amount)
    (asserts! (<= withdrawal-amount (- (get current-raised campaign-info) (get total-amount-disbursed disbursement-info))) error-insufficient-funds)
    
    ;; Transfer funds to charity organizer
    (try! (as-contract (stx-transfer? net-amount tx-sender (get campaign-organizer campaign-info))))
    
    ;; Transfer platform fee
    (if (> fee-amount u0)
      (try! (as-contract (stx-transfer? fee-amount tx-sender (var-get contract-admin-address))))
      true
    )
    
    ;; Update withdrawal record
    (map-set disbursement-registry
      { campaign-id: campaign-id }
      {
        total-amount-disbursed: (+ (get total-amount-disbursed disbursement-info) withdrawal-amount),
        latest-disbursement-block-height: block-height
      }
    )
    
    (ok net-amount)
  )
)

;; Verify charity (admin function)
(define-public (verify-charity (campaign-id uint))
  (let
    (
      (campaign-info (unwrap! (map-get? campaign-registry { campaign-id: campaign-id }) error-charity-not-found))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin-address)) error-not-authorized)
    
    (map-set campaign-registry
      { campaign-id: campaign-id }
      (merge campaign-info { is-verified: true })
    )
    
    (ok true)
  )
)

;; Pause/Resume charity
(define-public (update-charity-status (campaign-id uint) (updated-status uint))
  (let
    (
      (campaign-info (unwrap! (map-get? campaign-registry { campaign-id: campaign-id }) error-charity-not-found))
    )
    (asserts! 
      (or 
        (is-eq tx-sender (get campaign-organizer campaign-info))
        (is-eq tx-sender (var-get contract-admin-address))
      ) 
      error-not-authorized
    )
    (asserts! (<= updated-status u3) error-invalid-amount)
    
    (map-set campaign-registry
      { campaign-id: campaign-id }
      (merge campaign-info { campaign-status: updated-status })
    )
    
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-charity (campaign-id uint))
  (map-get? campaign-registry { campaign-id: campaign-id })
)

(define-read-only (get-donation (campaign-id uint) (contributor principal))
  (map-get? contributor-registry { campaign-id: campaign-id, contributor: contributor })
)

(define-read-only (get-donation-history (campaign-id uint) (contribution-id uint))
  (map-get? contribution-history-log { campaign-id: campaign-id, contribution-id: contribution-id })
)

(define-read-only (get-milestone (campaign-id uint) (milestone-id uint))
  (map-get? milestone-registry { campaign-id: campaign-id, milestone-id: milestone-id })
)

(define-read-only (get-charity-withdrawals (campaign-id uint))
  (map-get? disbursement-registry { campaign-id: campaign-id })
)

(define-read-only (get-charity-count)
  (var-get next-campaign-id)
)

(define-read-only (get-platform-fee)
  (var-get platform-service-fee-rate)
)

(define-read-only (get-charity-progress (campaign-id uint))
  (match (map-get? campaign-registry { campaign-id: campaign-id })
    campaign-info
      {
        raised-percentage: (/ (* (get current-raised campaign-info) u100) (get funding-goal campaign-info)),
        amount-remaining: (- (get funding-goal campaign-info) (get current-raised campaign-info)),
        time-remaining: (if (> (get deadline-block campaign-info) block-height) 
          (- (get deadline-block campaign-info) block-height) 
          u0),
        is-funded: (>= (get current-raised campaign-info) (get funding-goal campaign-info))
      }
    { raised-percentage: u0, amount-remaining: u0, time-remaining: u0, is-funded: false }
  )
)

(define-read-only (can-withdraw-funds (campaign-id uint) (milestone-id uint))
  (match (map-get? milestone-registry { campaign-id: campaign-id, milestone-id: milestone-id })
    milestone-info
      (and
        (is-eq (get milestone-status milestone-info) milestone-status-verified)
        (match (map-get? campaign-registry { campaign-id: campaign-id })
          campaign-info
            (>= (get current-raised campaign-info) (get milestone-funding-required milestone-info))
          false
        )
      )
    false
  )
)