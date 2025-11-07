;; title: incentive-administrator
;; version: 1.0.0
;; summary: Renewable energy incentive management platform
;; description: Process rebate applications, verify installation compliance, calculate incentives,
;;              distribute payments, and track program budgets for green energy adoption

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-PROGRAM-NOT-FOUND (err u201))
(define-constant ERR-APPLICATION-NOT-FOUND (err u202))
(define-constant ERR-INVALID-STATUS (err u203))
(define-constant ERR-INSUFFICIENT-BUDGET (err u204))
(define-constant ERR-ALREADY-PAID (err u205))
(define-constant ERR-NOT-VERIFIED (err u206))
(define-constant ERR-INVALID-AMOUNT (err u207))
(define-constant ERR-INVALID-PARAMETERS (err u208))
(define-constant ERR-DUPLICATE-APPLICATION (err u209))

;; Application status constants
(define-constant STATUS-PENDING u1)
(define-constant STATUS-VERIFIED u2)
(define-constant STATUS-APPROVED u3)
(define-constant STATUS-PAID u4)
(define-constant STATUS-REJECTED u5)

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var program-counter uint u0)
(define-data-var application-counter uint u0)

;; Incentive programs
(define-map programs
  { program-id: uint }
  {
    name: (string-ascii 100),
    program-type: (string-ascii 50),
    incentive-rate: uint,
    max-incentive: uint,
    total-budget: uint,
    allocated-budget: uint,
    is-active: bool,
    created-at: uint
  }
)

;; Rebate applications
(define-map applications
  { application-id: uint }
  {
    applicant: principal,
    program-id: uint,
    installation-details: (string-ascii 500),
    system-capacity: uint,
    installation-cost: uint,
    calculated-incentive: uint,
    status: uint,
    submitted-at: uint,
    verified-at: uint,
    paid-at: uint
  }
)

;; Compliance verifications
(define-map verifications
  { application-id: uint }
  {
    verifier: principal,
    verification-notes: (string-ascii 300),
    is-compliant: bool,
    verified-at: uint
  }
)

;; Payment records
(define-map payments
  { application-id: uint }
  {
    recipient: principal,
    amount: uint,
    paid-at: uint,
    payment-reference: (string-ascii 100)
  }
)

;; Applicant application tracking
(define-map applicant-applications
  { applicant: principal, index: uint }
  { application-id: uint }
)

;; Application count per applicant
(define-map applicant-application-count
  { applicant: principal }
  { count: uint }
)

;; Program administrators
(define-map program-admins
  { admin: principal }
  { is-admin: bool }
)

;; Create new incentive program
(define-public (create-program
  (name (string-ascii 100))
  (program-type (string-ascii 50))
  (incentive-rate uint)
  (max-incentive uint)
  (total-budget uint))
  (let
    (
      (program-id (+ (var-get program-counter) u1))
    )
    ;; Only contract owner can create programs
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    
    ;; Validate parameters
    (asserts! (> (len name) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> incentive-rate u0) ERR-INVALID-PARAMETERS)
    (asserts! (> total-budget u0) ERR-INVALID-PARAMETERS)
    
    ;; Create program
    (map-set programs
      { program-id: program-id }
      {
        name: name,
        program-type: program-type,
        incentive-rate: incentive-rate,
        max-incentive: max-incentive,
        total-budget: total-budget,
        allocated-budget: u0,
        is-active: true,
        created-at: stacks-block-height
      }
    )
    
    ;; Update counter
    (var-set program-counter program-id)
    
    (ok program-id)
  )
)

;; Submit rebate application
(define-public (submit-application
  (program-id uint)
  (installation-details (string-ascii 500))
  (system-capacity uint)
  (installation-cost uint))
  (let
    (
      (program (unwrap! (map-get? programs { program-id: program-id }) ERR-PROGRAM-NOT-FOUND))
      (application-id (+ (var-get application-counter) u1))
      (applicant tx-sender)
      (app-count (default-to { count: u0 } (map-get? applicant-application-count { applicant: applicant })))
      (new-count (+ (get count app-count) u1))
    )
    ;; Verify program is active
    (asserts! (get is-active program) ERR-INVALID-STATUS)
    
    ;; Validate parameters
    (asserts! (> (len installation-details) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> system-capacity u0) ERR-INVALID-PARAMETERS)
    (asserts! (> installation-cost u0) ERR-INVALID-PARAMETERS)
    
    ;; Create application
    (map-set applications
      { application-id: application-id }
      {
        applicant: applicant,
        program-id: program-id,
        installation-details: installation-details,
        system-capacity: system-capacity,
        installation-cost: installation-cost,
        calculated-incentive: u0,
        status: STATUS-PENDING,
        submitted-at: stacks-block-height,
        verified-at: u0,
        paid-at: u0
      }
    )
    
    ;; Track applicant applications
    (map-set applicant-applications
      { applicant: applicant, index: new-count }
      { application-id: application-id }
    )
    
    ;; Update application count
    (map-set applicant-application-count
      { applicant: applicant }
      { count: new-count }
    )
    
    ;; Update counter
    (var-set application-counter application-id)
    
    (ok application-id)
  )
)

;; Verify installation compliance
(define-public (verify-compliance
  (application-id uint)
  (verification-notes (string-ascii 300))
  (is-compliant bool))
  (let
    (
      (application (unwrap! (map-get? applications { application-id: application-id }) ERR-APPLICATION-NOT-FOUND))
    )
    ;; Only admins can verify
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    
    ;; Application must be pending
    (asserts! (is-eq (get status application) STATUS-PENDING) ERR-INVALID-STATUS)
    
    ;; Record verification
    (map-set verifications
      { application-id: application-id }
      {
        verifier: tx-sender,
        verification-notes: verification-notes,
        is-compliant: is-compliant,
        verified-at: stacks-block-height
      }
    )
    
    ;; Update application status
    (map-set applications
      { application-id: application-id }
      (merge application {
        status: (if is-compliant STATUS-VERIFIED STATUS-REJECTED),
        verified-at: stacks-block-height
      })
    )
    
    (ok is-compliant)
  )
)

;; Calculate incentive amount
(define-public (calculate-incentive (application-id uint))
  (let
    (
      (application (unwrap! (map-get? applications { application-id: application-id }) ERR-APPLICATION-NOT-FOUND))
      (program (unwrap! (map-get? programs { program-id: (get program-id application) }) ERR-PROGRAM-NOT-FOUND))
      (base-incentive (/ (* (get installation-cost application) (get incentive-rate program)) u100))
      (final-incentive (if (> base-incentive (get max-incentive program))
                          (get max-incentive program)
                          base-incentive))
    )
    ;; Must be verified and compliant
    (asserts! (is-eq (get status application) STATUS-VERIFIED) ERR-NOT-VERIFIED)
    
    ;; Check budget availability
    (asserts! (<= (+ (get allocated-budget program) final-incentive) (get total-budget program)) ERR-INSUFFICIENT-BUDGET)
    
    ;; Update application with calculated incentive
    (map-set applications
      { application-id: application-id }
      (merge application {
        calculated-incentive: final-incentive,
        status: STATUS-APPROVED
      })
    )
    
    ;; Update program budget allocation
    (map-set programs
      { program-id: (get program-id application) }
      (merge program {
        allocated-budget: (+ (get allocated-budget program) final-incentive)
      })
    )
    
    (ok final-incentive)
  )
)

;; Process payment
(define-public (process-payment
  (application-id uint)
  (payment-reference (string-ascii 100)))
  (let
    (
      (application (unwrap! (map-get? applications { application-id: application-id }) ERR-APPLICATION-NOT-FOUND))
    )
    ;; Only admins can process payments
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    
    ;; Must be approved
    (asserts! (is-eq (get status application) STATUS-APPROVED) ERR-INVALID-STATUS)
    
    ;; Verify not already paid
    (asserts! (is-eq (get paid-at application) u0) ERR-ALREADY-PAID)
    
    ;; Record payment
    (map-set payments
      { application-id: application-id }
      {
        recipient: (get applicant application),
        amount: (get calculated-incentive application),
        paid-at: stacks-block-height,
        payment-reference: payment-reference
      }
    )
    
    ;; Update application status
    (map-set applications
      { application-id: application-id }
      (merge application {
        status: STATUS-PAID,
        paid-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Add program administrator
(define-public (add-admin (admin principal))
  (begin
    ;; Only contract owner can add admins
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    
    (map-set program-admins
      { admin: admin }
      { is-admin: true }
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get program details
(define-read-only (get-program (program-id uint))
  (map-get? programs { program-id: program-id })
)

;; Get application details
(define-read-only (get-application (application-id uint))
  (map-get? applications { application-id: application-id })
)

;; Get verification details
(define-read-only (get-verification (application-id uint))
  (map-get? verifications { application-id: application-id })
)

;; Get payment details
(define-read-only (get-payment (application-id uint))
  (map-get? payments { application-id: application-id })
)

;; Get applicant's application by index
(define-read-only (get-applicant-application (applicant principal) (index uint))
  (match (map-get? applicant-applications { applicant: applicant, index: index })
    app-ref (map-get? applications { application-id: (get application-id app-ref) })
    none
  )
)

;; Get application count for applicant
(define-read-only (get-applicant-application-count (applicant principal))
  (default-to { count: u0 } (map-get? applicant-application-count { applicant: applicant }))
)

;; Get program budget status
(define-read-only (get-program-budget (program-id uint))
  (match (map-get? programs { program-id: program-id })
    program (ok {
      total: (get total-budget program),
      allocated: (get allocated-budget program),
      remaining: (- (get total-budget program) (get allocated-budget program))
    })
    ERR-PROGRAM-NOT-FOUND
  )
)

;; Check if address is admin
(define-read-only (is-admin (address principal))
  (match (map-get? program-admins { admin: address })
    admin-record (get is-admin admin-record)
    false
  )
)

;; Get total programs
(define-read-only (get-program-count)
  (ok (var-get program-counter))
)

;; Get total applications
(define-read-only (get-application-count)
  (ok (var-get application-counter))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok (var-get contract-owner))
)

