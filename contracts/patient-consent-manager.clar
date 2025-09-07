;; Patient Consent Manager
;; Manages patient consent for medical data access with privacy preservation

;; ===== CONSTANTS =====
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-consent-not-found (err u102))
(define-constant err-consent-expired (err u103))
(define-constant err-invalid-duration (err u104))
(define-constant err-self-consent (err u105))
(define-constant err-emergency-only (err u106))
(define-constant err-already-revoked (err u107))

;; Access types
(define-constant access-basic "basic")
(define-constant access-full "full")
(define-constant access-emergency "emergency")
(define-constant access-research "research")

;; ===== DATA VARIABLES =====
(define-data-var consent-id-nonce uint u0)
(define-data-var system-active bool true)
(define-data-var emergency-mode bool false)

;; ===== DATA MAPS =====

;; Patient consent records
(define-map patient-consents
  { patient: principal, accessor: principal, data-type: (string-ascii 32) }
  {
    consent-id: uint,
    granted-at: uint,
    expires-at: uint,
    access-level: (string-ascii 16),
    active: bool,
    revoked-at: (optional uint),
    purpose: (string-ascii 128),
    conditions: (string-ascii 256)
  }
)

;; Emergency access overrides
(define-map emergency-access
  { patient: principal, accessor: principal }
  {
    granted-by: principal,
    granted-at: uint,
    expires-at: uint,
    reason: (string-ascii 256),
    active: bool
  }
)

;; Authorized medical professionals
(define-map authorized-professionals principal bool)

;; Patient privacy preferences
(define-map patient-preferences
  principal
  {
    default-consent-duration: uint,
    allow-emergency-access: bool,
    require-explicit-consent: bool,
    data-retention-period: uint,
    notification-enabled: bool
  }
)

;; Consent audit trail
(define-map consent-audit
  uint ;; audit-id
  {
    consent-id: uint,
    patient: principal,
    accessor: principal,
    action: (string-ascii 32),
    timestamp: uint,
    details: (string-ascii 256)
  }
)

(define-data-var audit-id-nonce uint u0)

;; ===== PRIVATE FUNCTIONS =====

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-professional (professional principal))
  (default-to false (map-get? authorized-professionals professional))
)

(define-private (is-consent-valid (patient principal) (accessor principal) (data-type (string-ascii 32)))
  (match (map-get? patient-consents { patient: patient, accessor: accessor, data-type: data-type })
    consent (and 
              (get active consent)
              (> (get expires-at consent) block-height)
              (is-none (get revoked-at consent)))
    false
  )
)

(define-private (log-consent-action (consent-id uint) (patient principal) (accessor principal) (action (string-ascii 32)) (details (string-ascii 256)))
  (let ((audit-id (+ (var-get audit-id-nonce) u1)))
    (begin
      (var-set audit-id-nonce audit-id)
      (map-set consent-audit audit-id {
        consent-id: consent-id,
        patient: patient,
        accessor: accessor,
        action: action,
        timestamp: block-height,
        details: details
      })
      (ok audit-id)
    )
  )
)

;; ===== PUBLIC FUNCTIONS =====

(define-public (initialize)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set system-active true)
    (ok true)
  )
)

(define-public (add-authorized-professional (professional principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (map-set authorized-professionals professional true)
    (print { type: "professional-authorized", professional: professional })
    (ok true)
  )
)

(define-public (grant-consent
  (accessor principal)
  (data-type (string-ascii 32))
  (duration uint)
  (access-level (string-ascii 16))
  (purpose (string-ascii 128))
  (conditions (string-ascii 256))
)
  (let (
    (consent-id (+ (var-get consent-id-nonce) u1))
    (expires-at (+ block-height duration))
  )
    (begin
      (asserts! (not (is-eq tx-sender accessor)) err-self-consent)
      (asserts! (> duration u0) err-invalid-duration)
      (asserts! (is-authorized-professional accessor) err-not-authorized)
      
      (var-set consent-id-nonce consent-id)
      
      (map-set patient-consents 
        { patient: tx-sender, accessor: accessor, data-type: data-type }
        {
          consent-id: consent-id,
          granted-at: block-height,
          expires-at: expires-at,
          access-level: access-level,
          active: true,
          revoked-at: none,
          purpose: purpose,
          conditions: conditions
        }
      )
      
      (unwrap! (log-consent-action consent-id tx-sender accessor "granted" purpose) err-not-authorized)
      
      (print {
        type: "consent-granted",
        patient: tx-sender,
        accessor: accessor,
        data-type: data-type,
        expires-at: expires-at
      })
      
      (ok consent-id)
    )
  )
)

(define-public (revoke-consent (accessor principal) (data-type (string-ascii 32)))
  (let (
    (consent (unwrap! (map-get? patient-consents { patient: tx-sender, accessor: accessor, data-type: data-type }) err-consent-not-found))
  )
    (begin
      (asserts! (get active consent) err-already-revoked)
      
      (map-set patient-consents 
        { patient: tx-sender, accessor: accessor, data-type: data-type }
        (merge consent {
          active: false,
          revoked-at: (some block-height)
        })
      )
      
      (unwrap! (log-consent-action (get consent-id consent) tx-sender accessor "revoked" "Patient revoked consent") err-not-authorized)
      
      (print {
        type: "consent-revoked",
        patient: tx-sender,
        accessor: accessor,
        data-type: data-type
      })
      
      (ok true)
    )
  )
)

(define-public (grant-emergency-access
  (patient principal)
  (accessor principal)
  (duration uint)
  (reason (string-ascii 256))
)
  (let (
    (expires-at (+ block-height duration))
  )
    (begin
      (asserts! (is-authorized-professional tx-sender) err-not-authorized)
      (asserts! (or (var-get emergency-mode) (is-owner)) err-emergency-only)
      (asserts! (> duration u0) err-invalid-duration)
      
      (map-set emergency-access 
        { patient: patient, accessor: accessor }
        {
          granted-by: tx-sender,
          granted-at: block-height,
          expires-at: expires-at,
          reason: reason,
          active: true
        }
      )
      
      (print {
        type: "emergency-access-granted",
        patient: patient,
        accessor: accessor,
        granted-by: tx-sender,
        reason: reason
      })
      
      (ok true)
    )
  )
)

(define-public (set-patient-preferences
  (default-duration uint)
  (allow-emergency bool)
  (require-explicit bool)
  (retention-period uint)
  (notifications bool)
)
  (begin
    (map-set patient-preferences tx-sender {
      default-consent-duration: default-duration,
      allow-emergency-access: allow-emergency,
      require-explicit-consent: require-explicit,
      data-retention-period: retention-period,
      notification-enabled: notifications
    })
    
    (print {
      type: "preferences-updated",
      patient: tx-sender
    })
    
    (ok true)
  )
)

(define-public (toggle-emergency-mode)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set emergency-mode (not (var-get emergency-mode)))
    (print { type: "emergency-mode-toggled", active: (var-get emergency-mode) })
    (ok (var-get emergency-mode))
  )
)

;; ===== READ-ONLY FUNCTIONS =====

(define-read-only (get-consent (patient principal) (accessor principal) (data-type (string-ascii 32)))
  (map-get? patient-consents { patient: patient, accessor: accessor, data-type: data-type })
)

(define-read-only (has-valid-consent (patient principal) (accessor principal) (data-type (string-ascii 32)))
  (is-consent-valid patient accessor data-type)
)

(define-read-only (get-emergency-access (patient principal) (accessor principal))
  (map-get? emergency-access { patient: patient, accessor: accessor })
)

(define-read-only (get-patient-preferences (patient principal))
  (map-get? patient-preferences patient)
)

(define-read-only (is-professional-authorized (professional principal))
  (is-authorized-professional professional)
)

(define-read-only (is-emergency-mode-active)
  (var-get emergency-mode)
)

(define-read-only (get-consent-audit (audit-id uint))
  (map-get? consent-audit audit-id)
)

(define-read-only (get-system-stats)
  {
    total-consents: (var-get consent-id-nonce),
    total-audits: (var-get audit-id-nonce),
    system-active: (var-get system-active),
    emergency-mode: (var-get emergency-mode)
  }
)

