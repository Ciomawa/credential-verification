;; Academic Credential Verification System - Educational Achievement Registry
;; Enables secure verification and trading of academic credentials

(define-constant CREDENTIAL_ISSUER tx-sender)
(define-constant ERR_INVALID_ACCESS (err u6001))
(define-constant ERR_CREDENTIAL_MISSING (err u6002))
(define-constant ERR_DUPLICATE_CREDENTIAL (err u6003))
(define-constant ERR_INSUFFICIENT_BALANCE (err u6004))
(define-constant ERR_INVALID_VALUE (err u6005))
(define-constant ERR_SELF_TRANSFER (err u6006))
(define-constant ERR_HOLDER_MISMATCH (err u6007))
(define-constant ERR_INVALID_DATA (err u6008))
(define-constant ERR_VERIFICATION_EXPIRED (err u6009))
(define-constant ERR_VERIFICATION_INACTIVE (err u6010))

;; Academic credentials registry
(define-map academic-credentials uint {
    credential-contract: principal,
    credential-id: uint,
    credential-holder: principal,
    verification-value: uint,
    is-verified: bool,
    issuance-block: uint
})

;; Employer verification requests
(define-map employer-requests { credential-id: uint, employer: principal } {
    request-value: uint,
    expiration-block: uint,
    request-active: bool
})

;; Credential holder verification history
(define-map holder-verification-history principal {
    credentials-verified: uint,
    total-value: uint,
    active-credentials: uint
})

;; System parameters
(define-data-var verification-fee uint u300) ;; 3% in basis points
(define-data-var next-credential-id uint u1)
(define-data-var system-total-volume uint u0)

;; Enhanced security with strict validation
(define-public (issue-academic-credential (credential-contract <credential-trait>) (credential-id uint) (verification-value uint))
    (let ((issuance-id (var-get next-credential-id))
          (credential-holder tx-sender)
          (contract-principal (contract-of credential-contract)))
        
        ;; Strict validation
        (asserts! (> verification-value u0) ERR_INVALID_VALUE)
        (asserts! (<= verification-value u4000000000) ERR_INVALID_VALUE)
        (asserts! (<= credential-id u4294967295) ERR_INVALID_DATA)
        (asserts! (not (is-some (map-get? academic-credentials issuance-id))) ERR_DUPLICATE_CREDENTIAL)
        
        ;; Verify holder owns credential
        (asserts! (is-some (unwrap-panic (contract-call? credential-contract get-owner credential-id))) ERR_HOLDER_MISMATCH)
        
        ;; Create credential record
        (map-set academic-credentials issuance-id {
            credential-contract: contract-principal,
            credential-id: credential-id,
            credential-holder: credential-holder,
            verification-value: verification-value,
            is-verified: true,
            issuance-block: stacks-block-height
        })
        
        ;; Update holder history
        (let ((holder-record (default-to { credentials-verified: u0, total-value: u0, active-credentials: u0 }
                                          (map-get? holder-verification-history credential-holder))))
            (map-set holder-verification-history credential-holder
                (merge holder-record { active-credentials: (+ (get active-credentials holder-record) u1) }))
        )
        
        (var-set next-credential-id (+ issuance-id u1))
        (ok issuance-id)
    ))

(define-public (verify-credential-value (issuance-id uint))
    (let ((credential (unwrap! (map-get? academic-credentials issuance-id) ERR_CREDENTIAL_MISSING))
          (employer tx-sender)
          (amount (get verification-value credential))
          (holder (get credential-holder credential))
          (fee (/ (* amount (var-get verification-fee)) u10000))
          (holder-payout (- amount fee)))
        
        (asserts! (get is-verified credential) ERR_CREDENTIAL_MISSING)
        (asserts! (not (is-eq employer holder)) ERR_SELF_TRANSFER)
        
        ;; Execute verification payment
        (try! (stx-transfer? holder-payout employer holder))
        (try! (stx-transfer? fee employer CREDENTIAL_ISSUER))
        
        ;; Update credential status
        (map-set academic-credentials issuance-id (merge credential { is-verified: false }))
        
        ;; Update history
        (let ((holder-record (default-to { credentials-verified: u0, total-value: u0, active-credentials: u0 }
                                          (map-get? holder-verification-history holder)))
              (employer-record (default-to { credentials-verified: u0, total-value: u0, active-credentials: u0 }
                                           (map-get? holder-verification-history employer))))
            (map-set holder-verification-history holder
                (merge holder-record {
                    credentials-verified: (+ (get credentials-verified holder-record) u1),
                    total-value: (+ (get total-value holder-record) amount),
                    active-credentials: (- (get active-credentials holder-record) u1)
                }))
            (map-set holder-verification-history employer
                (merge employer-record {
                    total-value: (+ (get total-value employer-record) amount)
                }))
        )
        
        (var-set system-total-volume (+ (var-get system-total-volume) amount))
        (ok true)
    ))

(define-public (submit-employer-request (issuance-id uint) (request-value uint) (validity-period uint))
    (let ((credential (unwrap! (map-get? academic-credentials issuance-id) ERR_CREDENTIAL_MISSING))
          (employer tx-sender))
        
        (asserts! (> request-value u0) ERR_INVALID_VALUE)
        (asserts! (<= request-value u4000000000) ERR_INVALID_VALUE)
        (asserts! (> validity-period u0) ERR_INVALID_DATA)
        (asserts! (<= validity-period u288000) ERR_INVALID_DATA)
        
        (let ((expiration (+ stacks-block-height validity-period)))
            (asserts! (get is-verified credential) ERR_CREDENTIAL_MISSING)
            (asserts! (not (is-eq employer (get credential-holder credential))) ERR_SELF_TRANSFER)
            
            ;; Lock request amount
            (try! (stx-transfer? request-value employer (as-contract tx-sender)))
            
            ;; Record request
            (map-set employer-requests { credential-id: issuance-id, employer: employer } {
                request-value: request-value,
                expiration-block: expiration,
                request-active: true
            })
            
            (ok true)
        )
    ))

(define-public (accept-employer-request (issuance-id uint) (employer principal))
    (let ((credential (unwrap! (map-get? academic-credentials issuance-id) ERR_CREDENTIAL_MISSING))
          (holder tx-sender)
          (request-key { credential-id: issuance-id, employer: employer }))
        
        (asserts! (> issuance-id u0) ERR_INVALID_DATA)
        (asserts! (<= issuance-id (var-get next-credential-id)) ERR_INVALID_DATA)
        
        (let ((request (unwrap! (map-get? employer-requests request-key) ERR_CREDENTIAL_MISSING))
              (amount (get request-value request))
              (fee (/ (* amount (var-get verification-fee)) u10000))
              (holder-payout (- amount fee)))
            
            (asserts! (is-eq holder (get credential-holder credential)) ERR_INVALID_ACCESS)
            (asserts! (get is-verified credential) ERR_CREDENTIAL_MISSING)
            (asserts! (get request-active request) ERR_VERIFICATION_INACTIVE)
            (asserts! (<= stacks-block-height (get expiration-block request)) ERR_VERIFICATION_EXPIRED)
            
            ;; Release from escrow
            (try! (as-contract (stx-transfer? holder-payout tx-sender holder)))
            (try! (as-contract (stx-transfer? fee tx-sender CREDENTIAL_ISSUER)))
            
            ;; Update records
            (map-set academic-credentials issuance-id (merge credential { is-verified: false }))
            (map-set employer-requests request-key (merge request { request-active: false }))
            
            (var-set system-total-volume (+ (var-get system-total-volume) amount))
            (ok true)
        )
    ))

(define-public (revoke-credential (issuance-id uint))
    (let ((credential (unwrap! (map-get? academic-credentials issuance-id) ERR_CREDENTIAL_MISSING)))
        (asserts! (is-eq tx-sender (get credential-holder credential)) ERR_INVALID_ACCESS)
        (asserts! (get is-verified credential) ERR_CREDENTIAL_MISSING)
        
        (map-set academic-credentials issuance-id (merge credential { is-verified: false }))
        (ok true)
    ))

(define-public (reclaim-expired-employer-request (issuance-id uint))
    (let ((request-key { credential-id: issuance-id, employer: tx-sender }))
        (asserts! (> issuance-id u0) ERR_INVALID_DATA)
        (asserts! (<= issuance-id (var-get next-credential-id)) ERR_INVALID_DATA)
        
        (let ((request (unwrap! (map-get? employer-requests request-key) ERR_CREDENTIAL_MISSING)))
            (asserts! (get request-active request) ERR_VERIFICATION_INACTIVE)
            (asserts! (> stacks-block-height (get expiration-block request)) ERR_INVALID_ACCESS)
            
            (try! (as-contract (stx-transfer? (get request-value request) tx-sender tx-sender)))
            (map-set employer-requests request-key (merge request { request-active: false }))
            (ok (get request-value request))
        )
    ))

(define-public (update-verification-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CREDENTIAL_ISSUER) ERR_INVALID_ACCESS)
        (asserts! (<= new-fee u1000) ERR_INVALID_VALUE)
        (var-set verification-fee new-fee)
        (ok new-fee)
    ))

;; Read-only functions
(define-read-only (get-academic-credential (issuance-id uint))
    (map-get? academic-credentials issuance-id))

(define-read-only (get-employer-request (issuance-id uint) (employer principal))
    (map-get? employer-requests { credential-id: issuance-id, employer: employer }))

(define-read-only (get-holder-verification-history (credential-holder principal))
    (map-get? holder-verification-history credential-holder))

(define-read-only (get-verification-fee)
    (var-get verification-fee))

(define-read-only (get-system-volume)
    (var-get system-total-volume))

(define-read-only (calculate-verification-fee (amount uint))
    (let ((fee (/ (* amount (var-get verification-fee)) u10000)))
        {
            verification-fee: fee,
            holder-payout: (- amount fee)
        }
    ))

;; Credential trait
(define-trait credential-trait
    (
        (get-owner (uint) (response (optional principal) uint))
        (transfer (uint principal principal) (response bool uint))
    ))
