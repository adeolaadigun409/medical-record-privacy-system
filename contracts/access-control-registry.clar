;; Access Control Registry
;; Controls and audits access to medical records with role-based permissions

;; ===== CONSTANTS =====
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-authorized (err u201))
(define-constant err-access-denied (err u202))
(define-constant err-invalid-role (err u203))
(define-constant err-institution-not-found (err u204))
(define-constant err-user-not-found (err u205))
(define-constant err-session-expired (err u206))
(define-constant err-max-attempts-exceeded (err u207))

;; Role definitions
(define-constant role-doctor "doctor")
(define-constant role-nurse "nurse")
(define-constant role-admin "admin")
(define-constant role-researcher "researcher")
(define-constant role-emergency "emergency")

;; Session duration (blocks)
(define-constant default-session-duration u144) ;; ~24 hours
(define-constant max-failed-attempts u3)

;; ===== DATA VARIABLES =====
(define-data-var access-log-nonce uint u0)
(define-data-var session-nonce uint u0)
(define-data-var institution-nonce uint u0)
(define-data-var registry-active bool true)

;; ===== DATA MAPS =====

;; Medical institutions
(define-map medical-institutions
  uint ;; institution-id
  {
    name: (string-ascii 128),
    license-number: (string-ascii 64),
    address: (string-ascii 256),
    contact-info: (string-ascii 128),
    registration-date: uint,
    verified: bool,
    active: bool,
    compliance-score: uint
  }
)

;; Medical professionals and their roles
(define-map medical-professionals
  principal
  {
    institution-id: uint,
    role: (string-ascii 16),
    license-number: (string-ascii 64),
    specialization: (string-ascii 64),
    verified: bool,
    active: bool,
    clearance-level: uint,
    last-training: uint
  }
)

;; Active sessions
(define-map active-sessions
  principal
  {
    session-id: uint,
    institution-id: uint,
    role: (string-ascii 16),
    started-at: uint,
    expires-at: uint,
    ip-hash: (string-ascii 64),
    active: bool
  }
)

;; Access attempts tracking
(define-map access-attempts
  principal
  {
    failed-attempts: uint,
    last-attempt: uint,
    locked-until: (optional uint)
  }
)

;; Medical record access log
(define-map access-log
  uint ;; log-id
  {
    accessor: principal,
    patient: principal,
    record-type: (string-ascii 32),
    action: (string-ascii 16), ;; read, write, delete
    timestamp: uint,
    session-id: uint,
    success: bool,
    reason: (optional (string-ascii 128)),
    ip-hash: (string-ascii 64)
  }
)

;; Patient data categories and access levels
(define-map data-access-matrix
  { role: (string-ascii 16), data-type: (string-ascii 32) }
  {
    read-access: bool,
    write-access: bool,
    delete-access: bool,
    requires-consent: bool,
    emergency-override: bool
  }
)

;; Compliance reporting
(define-map compliance-reports
  uint ;; report-id
  {
    institution-id: uint,
    period-start: uint,
    period-end: uint,
    total-accesses: uint,
    violations: uint,
    generated-by: principal,
    generated-at: uint
  }
)

(define-data-var report-nonce uint u0)

;; ===== PRIVATE FUNCTIONS =====

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-valid-role (role (string-ascii 16)))
  (or
    (is-eq role role-doctor)
    (or
      (is-eq role role-nurse)
      (or
        (is-eq role role-admin)
        (or
          (is-eq role role-researcher)
          (is-eq role role-emergency)
        )
      )
    )
  )
)

(define-private (is-session-valid (user principal))
  (match (map-get? active-sessions user)
    session (and
              (get active session)
              (> (get expires-at session) block-height))
    false
  )
)

(define-private (log-access-attempt (accessor principal) (patient principal) (record-type (string-ascii 32)) (action (string-ascii 16)) (success bool) (reason (optional (string-ascii 128))))
  (let (
    (log-id (+ (var-get access-log-nonce) u1))
    (session-id (match (map-get? active-sessions accessor)
                  session (get session-id session)
                  u0))
  )
    (begin
      (var-set access-log-nonce log-id)
      (map-set access-log log-id {
        accessor: accessor,
        patient: patient,
        record-type: record-type,
        action: action,
        timestamp: block-height,
        session-id: session-id,
        success: success,
        reason: reason,
        ip-hash: "hash-placeholder"
      })
      log-id
    )
  )
)

;; ===== PUBLIC FUNCTIONS =====

(define-public (initialize)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set registry-active true)
    ;; Set default access matrix
    (map-set data-access-matrix { role: role-doctor, data-type: "medical-history" } {
      read-access: true, write-access: true, delete-access: false,
      requires-consent: true, emergency-override: true
    })
    (ok true)
  )
)

(define-public (register-institution
  (name (string-ascii 128))
  (license-number (string-ascii 64))
  (address (string-ascii 256))
  (contact-info (string-ascii 128))
)
  (let (
    (institution-id (+ (var-get institution-nonce) u1))
  )
    (begin
      (asserts! (is-owner) err-owner-only)
      
      (var-set institution-nonce institution-id)
      
      (map-set medical-institutions institution-id {
        name: name,
        license-number: license-number,
        address: address,
        contact-info: contact-info,
        registration-date: block-height,
        verified: false,
        active: true,
        compliance-score: u100
      })
      
      (print {
        type: "institution-registered",
        institution-id: institution-id,
        name: name
      })
      
      (ok institution-id)
    )
  )
)

(define-public (register-professional
  (professional principal)
  (institution-id uint)
  (role (string-ascii 16))
  (license-number (string-ascii 64))
  (specialization (string-ascii 64))
  (clearance-level uint)
)
  (begin
    (asserts! (is-owner) err-owner-only)
    (asserts! (is-valid-role role) err-invalid-role)
    
    (map-set medical-professionals professional {
      institution-id: institution-id,
      role: role,
      license-number: license-number,
      specialization: specialization,
      verified: false,
      active: true,
      clearance-level: clearance-level,
      last-training: block-height
    })
    
    (print {
      type: "professional-registered",
      professional: professional,
      role: role,
      institution-id: institution-id
    })
    
    (ok true)
  )
)

(define-public (create-session (ip-hash (string-ascii 64)))
  (let (
    (professional (unwrap! (map-get? medical-professionals tx-sender) err-user-not-found))
    (session-id (+ (var-get session-nonce) u1))
    (expires-at (+ block-height default-session-duration))
  )
    (begin
      (asserts! (get verified professional) err-not-authorized)
      (asserts! (get active professional) err-not-authorized)
      
      (var-set session-nonce session-id)
      
      (map-set active-sessions tx-sender {
        session-id: session-id,
        institution-id: (get institution-id professional),
        role: (get role professional),
        started-at: block-height,
        expires-at: expires-at,
        ip-hash: ip-hash,
        active: true
      })
      
      (print {
        type: "session-created",
        professional: tx-sender,
        session-id: session-id,
        expires-at: expires-at
      })
      
      (ok session-id)
    )
  )
)

(define-public (request-access
  (patient principal)
  (record-type (string-ascii 32))
  (action (string-ascii 16))
  (justification (string-ascii 128))
)
  (let (
    (professional (unwrap! (map-get? medical-professionals tx-sender) err-user-not-found))
    (access-rules (map-get? data-access-matrix { role: (get role professional), data-type: record-type }))
  )
    (begin
      (asserts! (is-session-valid tx-sender) err-session-expired)
      (asserts! (get active professional) err-not-authorized)
      
      ;; Check access permissions based on role and data type
      (match access-rules
        rules
        (begin
          (asserts! (get read-access rules) err-access-denied)
          
          ;; Log successful access
          (log-access-attempt tx-sender patient record-type action true (some justification))
          
          (print {
            type: "access-granted",
            accessor: tx-sender,
            patient: patient,
            record-type: record-type,
            action: action
          })
          
          (ok true)
        )
        (begin
          ;; Log failed access attempt
          (log-access-attempt tx-sender patient record-type action false (some "Access denied - no permissions"))
          err-access-denied
        )
      )
    )
  )
)

(define-public (end-session)
  (match (map-get? active-sessions tx-sender)
    session
    (begin
      (map-set active-sessions tx-sender (merge session { active: false }))
      (print { type: "session-ended", professional: tx-sender })
      (ok true)
    )
    err-user-not-found
  )
)

(define-public (verify-professional (professional principal))
  (let (
    (prof-data (unwrap! (map-get? medical-professionals professional) err-user-not-found))
  )
    (begin
      (asserts! (is-owner) err-owner-only)
      
      (map-set medical-professionals professional (merge prof-data { verified: true }))
      
      (print {
        type: "professional-verified",
        professional: professional
      })
      
      (ok true)
    )
  )
)

(define-public (generate-compliance-report
  (institution-id uint)
  (period-start uint)
  (period-end uint)
)
  (let (
    (report-id (+ (var-get report-nonce) u1))
  )
    (begin
      (asserts! (is-owner) err-owner-only)
      
      (var-set report-nonce report-id)
      
      ;; This would calculate actual metrics in a full implementation
      (map-set compliance-reports report-id {
        institution-id: institution-id,
        period-start: period-start,
        period-end: period-end,
        total-accesses: u0, ;; Would be calculated
        violations: u0, ;; Would be calculated
        generated-by: tx-sender,
        generated-at: block-height
      })
      
      (print {
        type: "compliance-report-generated",
        report-id: report-id,
        institution-id: institution-id
      })
      
      (ok report-id)
    )
  )
)

;; ===== READ-ONLY FUNCTIONS =====

(define-read-only (get-institution (institution-id uint))
  (map-get? medical-institutions institution-id)
)

(define-read-only (get-professional (professional principal))
  (map-get? medical-professionals professional)
)

(define-read-only (get-active-session (professional principal))
  (map-get? active-sessions professional)
)

(define-read-only (get-access-log (log-id uint))
  (map-get? access-log log-id)
)

(define-read-only (get-compliance-report (report-id uint))
  (map-get? compliance-reports report-id)
)

(define-read-only (has-access-permission (professional principal) (data-type (string-ascii 32)))
  (match (map-get? medical-professionals professional)
    prof-data
    (match (map-get? data-access-matrix { role: (get role prof-data), data-type: data-type })
      access-rules (get read-access access-rules)
      false
    )
    false
  )
)

(define-read-only (get-system-stats)
  {
    total-institutions: (var-get institution-nonce),
    total-access-logs: (var-get access-log-nonce),
    total-sessions: (var-get session-nonce),
    total-reports: (var-get report-nonce),
    registry-active: (var-get registry-active)
  }
)

