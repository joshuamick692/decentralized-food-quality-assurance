;; Compliance Monitoring System Contract
;; Monitors food safety compliance and regulatory adherence, tracks inspection results,
;; manages corrective actions, coordinates with authorities, and ensures food safety standards
;; are maintained throughout the supply chain ecosystem

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u400))
(define-constant ERR-INVALID-FACILITY (err u401))
(define-constant ERR-INVALID-INSPECTION (err u402))
(define-constant ERR-INVALID-VIOLATION (err u403))
(define-constant ERR-COMPLIANCE-FAILURE (err u404))
(define-constant ERR-INVALID-STANDARD (err u405))
(define-constant ERR-CERTIFICATE-EXPIRED (err u406))
(define-constant MAX-FACILITIES u50000)
(define-constant MAX-VIOLATIONS-PER-INSPECTION u20)
(define-constant MIN-COMPLIANCE-SCORE u75)
(define-constant CERTIFICATE-VALIDITY-DAYS u365)
(define-constant CRITICAL-VIOLATION-THRESHOLD u3)

;; Data Maps and Variables
(define-map compliance-standards
  { standard-id: uint }
  {
    name: (string-ascii 64),
    description: (string-ascii 256),
    regulatory-body: (string-ascii 64),
    requirements: (list 15 uint),
    minimum-score: uint,
    validity-period: uint,
    enforcement-level: (string-ascii 16),
    last-updated: uint,
    active-status: bool
  }
)

(define-map food-facilities
  { facility-id: uint }
  {
    name: (string-ascii 64),
    facility-type: (string-ascii 32),
    location: (string-ascii 128),
    license-number: (string-ascii 32),
    operator: principal,
    registration-date: uint,
    compliance-score: uint,
    certification-status: (string-ascii 16),
    last-inspection-date: uint,
    risk-category: (string-ascii 16)
  }
)

(define-map regulatory-inspections
  { inspection-id: uint }
  {
    facility-id: uint,
    inspector-id: uint,
    inspection-date: uint,
    inspection-type: (string-ascii 32),
    standards-checked: (list 10 uint),
    overall-score: uint,
    violations-found: uint,
    critical-violations: uint,
    inspection-status: (string-ascii 16),
    follow-up-required: bool,
    report-submitted: bool
  }
)

(define-map compliance-violations
  { violation-id: uint }
  {
    facility-id: uint,
    inspection-id: uint,
    violation-type: uint,
    severity-level: uint,
    description: (string-ascii 256),
    regulatory-reference: (string-ascii 64),
    detected-date: uint,
    status: (string-ascii 16),
    corrective-action-required: bool,
    penalty-amount: uint
  }
)

(define-map corrective-actions
  { action-id: uint }
  {
    violation-id: uint,
    facility-id: uint,
    action-description: (string-ascii 256),
    implementation-date: uint,
    completion-deadline: uint,
    responsible-party: (string-ascii 64),
    verification-required: bool,
    status: (string-ascii 16),
    effectiveness-rating: uint
  }
)

(define-map regulatory-authorities
  { authority-id: uint }
  {
    name: (string-ascii 64),
    jurisdiction: (string-ascii 64),
    contact-information: (string-ascii 128),
    authority-type: (string-ascii 32),
    enforcement-powers: (list 10 uint),
    active-status: bool,
    last-communication: uint
  }
)

(define-map compliance-certificates
  { certificate-id: uint }
  {
    facility-id: uint,
    standard-id: uint,
    issue-date: uint,
    expiry-date: uint,
    certification-body: (string-ascii 64),
    certificate-number: (string-ascii 32),
    validity-status: (string-ascii 16),
    renewal-required: bool,
    audit-score: uint
  }
)

(define-map inspection-schedules
  { schedule-id: uint }
  {
    facility-id: uint,
    scheduled-date: uint,
    inspection-type: (string-ascii 32),
    inspector-assigned: uint,
    priority-level: uint,
    preparation-required: bool,
    notification-sent: bool,
    status: (string-ascii 16)
  }
)

(define-data-var standard-counter uint u0)
(define-data-var facility-counter uint u0)
(define-data-var inspection-counter uint u0)
(define-data-var violation-counter uint u0)
(define-data-var action-counter uint u0)
(define-data-var certificate-counter uint u0)
(define-data-var total-facilities-registered uint u0)
(define-data-var global-monitoring-enabled bool true)
(define-data-var critical-violations-reported uint u0)

;; Private Functions
(define-private (is-authorized (user principal))
  (or (is-eq user CONTRACT-OWNER)
      (is-eq user tx-sender)
  )
)

(define-private (calculate-compliance-score (violations-found uint) (critical-violations uint) (standards-met uint) (total-standards uint))
  (let ((violation-penalty (* violations-found u5))
        (critical-penalty (* critical-violations u10))
        (compliance-percentage (if (> total-standards u0) (/ (* standards-met u100) total-standards) u0)))
    (let ((base-score compliance-percentage)
          (adjusted-score (- base-score (+ violation-penalty critical-penalty))))
      (if (< adjusted-score u0) u0 adjusted-score)
    )
  )
)

(define-private (is-certificate-expired (expiry-date uint))
  (>= block-height expiry-date)
)

(define-private (requires-immediate-action (violation-severity uint))
  (>= violation-severity u8) ;; Severity 8-10 requires immediate action
)

(define-private (calculate-risk-category (compliance-score uint) (critical-violations uint))
  (if (and (>= compliance-score u90) (is-eq critical-violations u0))
    "low-risk"
    (if (and (>= compliance-score u70) (<= critical-violations u2))
      "medium-risk"
      "high-risk"
    )
  )
)

(define-private (update-facility-compliance (facility-id uint) (new-score uint) (violation-count uint))
  (let ((facility (map-get? food-facilities { facility-id: facility-id })))
    (if (is-some facility)
      (let ((risk-category (calculate-risk-category new-score violation-count)))
        (map-set food-facilities
          { facility-id: facility-id }
          (merge (unwrap-panic facility) {
            compliance-score: new-score,
            last-inspection-date: block-height,
            risk-category: risk-category
          })
        )
        (ok true)
      )
      (err ERR-INVALID-FACILITY)
    )
  )
)

;; Public Functions

;; Register a new compliance standard
(define-public (register-compliance-standard (standard-id uint) (name (string-ascii 64)) (description (string-ascii 256)) (regulatory-body (string-ascii 64)) (requirements (list 15 uint)))
  (begin
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? compliance-standards { standard-id: standard-id })) ERR-INVALID-STANDARD)
    (map-set compliance-standards
      { standard-id: standard-id }
      {
        name: name,
        description: description,
        regulatory-body: regulatory-body,
        requirements: requirements,
        minimum-score: MIN-COMPLIANCE-SCORE,
        validity-period: CERTIFICATE-VALIDITY-DAYS,
        enforcement-level: "mandatory",
        last-updated: block-height,
        active-status: true
      }
    )
    (var-set standard-counter (+ (var-get standard-counter) u1))
    (ok standard-id)
  )
)

;; Register a food facility for compliance monitoring
(define-public (register-food-facility (facility-id uint) (name (string-ascii 64)) (facility-type (string-ascii 32)) (location (string-ascii 128)) (license-number (string-ascii 32)))
  (begin
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (< facility-id MAX-FACILITIES) ERR-INVALID-FACILITY)
    (asserts! (is-none (map-get? food-facilities { facility-id: facility-id })) ERR-INVALID-FACILITY)
    (map-set food-facilities
      { facility-id: facility-id }
      {
        name: name,
        facility-type: facility-type,
        location: location,
        license-number: license-number,
        operator: tx-sender,
        registration-date: block-height,
        compliance-score: u100,
        certification-status: "pending",
        last-inspection-date: u0,
        risk-category: "medium-risk"
      }
    )
    (var-set total-facilities-registered (+ (var-get total-facilities-registered) u1))
    (var-set facility-counter (+ (var-get facility-counter) u1))
    (ok facility-id)
  )
)

;; Schedule a regulatory inspection
(define-public (schedule-inspection (facility-id uint) (inspection-type (string-ascii 32)) (scheduled-date uint) (inspector-id uint) (priority uint))
  (let ((facility (map-get? food-facilities { facility-id: facility-id }))
        (schedule-id (+ (var-get inspection-counter) u1)))
    (asserts! (is-some facility) ERR-INVALID-FACILITY)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (map-set inspection-schedules
      { schedule-id: schedule-id }
      {
        facility-id: facility-id,
        scheduled-date: scheduled-date,
        inspection-type: inspection-type,
        inspector-assigned: inspector-id,
        priority-level: priority,
        preparation-required: true,
        notification-sent: false,
        status: "scheduled"
      }
    )
    (ok schedule-id)
  )
)

;; Conduct regulatory inspection and record results
(define-public (conduct-inspection (facility-id uint) (inspector-id uint) (standards-checked (list 10 uint)) (violations-found uint) (critical-violations uint))
  (let ((facility (map-get? food-facilities { facility-id: facility-id }))
        (inspection-id (+ (var-get inspection-counter) u1)))
    (asserts! (is-some facility) ERR-INVALID-FACILITY)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (<= violations-found MAX-VIOLATIONS-PER-INSPECTION) ERR-INVALID-INSPECTION)
    
    (let ((compliance-score (calculate-compliance-score violations-found critical-violations (len standards-checked) u10))
          (inspection-status (if (>= compliance-score MIN-COMPLIANCE-SCORE) "passed" "failed")))
      
      (map-set regulatory-inspections
        { inspection-id: inspection-id }
        {
          facility-id: facility-id,
          inspector-id: inspector-id,
          inspection-date: block-height,
          inspection-type: "routine",
          standards-checked: standards-checked,
          overall-score: compliance-score,
          violations-found: violations-found,
          critical-violations: critical-violations,
          inspection-status: inspection-status,
          follow-up-required: (> critical-violations u0),
          report-submitted: false
        }
      )
      
      ;; Update facility compliance
      (unwrap-panic (update-facility-compliance facility-id compliance-score critical-violations))
      
      ;; Update critical violations counter
      (var-set critical-violations-reported (+ (var-get critical-violations-reported) critical-violations))
      
      (var-set inspection-counter inspection-id)
      (ok inspection-id)
    )
  )
)

;; Report a compliance violation
(define-public (report-violation (facility-id uint) (inspection-id uint) (violation-type uint) (severity uint) (description (string-ascii 256)))
  (let ((facility (map-get? food-facilities { facility-id: facility-id }))
        (inspection (map-get? regulatory-inspections { inspection-id: inspection-id }))
        (violation-id (+ (var-get violation-counter) u1)))
    (asserts! (is-some facility) ERR-INVALID-FACILITY)
    (asserts! (is-some inspection) ERR-INVALID-INSPECTION)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (<= severity u10) ERR-INVALID-VIOLATION)
    
    (let ((penalty-amount (if (requires-immediate-action severity) u10000 u1000)))
      (map-set compliance-violations
        { violation-id: violation-id }
        {
          facility-id: facility-id,
          inspection-id: inspection-id,
          violation-type: violation-type,
          severity-level: severity,
          description: description,
          regulatory-reference: "FDA-21CFR",
          detected-date: block-height,
          status: "open",
          corrective-action-required: (requires-immediate-action severity),
          penalty-amount: penalty-amount
        }
      )
      
      (var-set violation-counter violation-id)
      (ok violation-id)
    )
  )
)

;; Track corrective action for a violation
(define-public (track-corrective-action (violation-id uint) (action-description (string-ascii 256)) (completion-deadline uint) (responsible-party (string-ascii 64)))
  (let ((violation (map-get? compliance-violations { violation-id: violation-id }))
        (action-id (+ (var-get action-counter) u1)))
    (asserts! (is-some violation) ERR-INVALID-VIOLATION)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (map-set corrective-actions
      { action-id: action-id }
      {
        violation-id: violation-id,
        facility-id: (get facility-id (unwrap-panic violation)),
        action-description: action-description,
        implementation-date: block-height,
        completion-deadline: completion-deadline,
        responsible-party: responsible-party,
        verification-required: true,
        status: "in-progress",
        effectiveness-rating: u0
      }
    )
    (var-set action-counter action-id)
    (ok action-id)
  )
)

;; Issue compliance certificate
(define-public (issue-compliance-certificate (facility-id uint) (standard-id uint) (certification-body (string-ascii 64)) (audit-score uint))
  (let ((facility (map-get? food-facilities { facility-id: facility-id }))
        (standard (map-get? compliance-standards { standard-id: standard-id }))
        (certificate-id (+ (var-get certificate-counter) u1)))
    (asserts! (is-some facility) ERR-INVALID-FACILITY)
    (asserts! (is-some standard) ERR-INVALID-STANDARD)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (>= audit-score MIN-COMPLIANCE-SCORE) ERR-COMPLIANCE-FAILURE)
    
    (let ((expiry-date (+ block-height CERTIFICATE-VALIDITY-DAYS))
          (certificate-number "CERT-000001"))
      (map-set compliance-certificates
        { certificate-id: certificate-id }
        {
          facility-id: facility-id,
          standard-id: standard-id,
          issue-date: block-height,
          expiry-date: expiry-date,
          certification-body: certification-body,
          certificate-number: certificate-number,
          validity-status: "valid",
          renewal-required: false,
          audit-score: audit-score
        }
      )
      
      ;; Update facility certification status
      (map-set food-facilities
        { facility-id: facility-id }
        (merge (unwrap-panic facility) { certification-status: "certified" })
      )
      
      (var-set certificate-counter certificate-id)
      (ok certificate-id)
    )
  )
)

;; Update violation status
(define-public (update-violation-status (violation-id uint) (new-status (string-ascii 16)))
  (let ((violation (map-get? compliance-violations { violation-id: violation-id })))
    (asserts! (is-some violation) ERR-INVALID-VIOLATION)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (map-set compliance-violations
      { violation-id: violation-id }
      (merge (unwrap-panic violation) { status: new-status })
    )
    (ok new-status)
  )
)

;; Complete corrective action
(define-public (complete-corrective-action (action-id uint) (effectiveness-rating uint))
  (let ((action (map-get? corrective-actions { action-id: action-id })))
    (asserts! (is-some action) ERR-INVALID-VIOLATION)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (<= effectiveness-rating u10) ERR-INVALID-VIOLATION)
    (map-set corrective-actions
      { action-id: action-id }
      (merge (unwrap-panic action) {
        status: "completed",
        effectiveness-rating: effectiveness-rating
      })
    )
    (ok effectiveness-rating)
  )
)

;; Read-only Functions

;; Get compliance standard information
(define-read-only (get-compliance-standard (standard-id uint))
  (map-get? compliance-standards { standard-id: standard-id })
)

;; Get food facility information
(define-read-only (get-food-facility (facility-id uint))
  (map-get? food-facilities { facility-id: facility-id })
)

;; Get inspection results
(define-read-only (get-inspection-results (inspection-id uint))
  (map-get? regulatory-inspections { inspection-id: inspection-id })
)

;; Get violation details
(define-read-only (get-violation-details (violation-id uint))
  (map-get? compliance-violations { violation-id: violation-id })
)

;; Get corrective action information
(define-read-only (get-corrective-action (action-id uint))
  (map-get? corrective-actions { action-id: action-id })
)

;; Get compliance certificate
(define-read-only (get-compliance-certificate (certificate-id uint))
  (map-get? compliance-certificates { certificate-id: certificate-id })
)

;; Get inspection schedule
(define-read-only (get-inspection-schedule (schedule-id uint))
  (map-get? inspection-schedules { schedule-id: schedule-id })
)

;; Get compliance monitoring statistics
(define-read-only (get-compliance-stats)
  {
    total-standards: (var-get standard-counter),
    total-facilities: (var-get total-facilities-registered),
    total-inspections: (var-get inspection-counter),
    total-violations: (var-get violation-counter),
    total-corrective-actions: (var-get action-counter),
    total-certificates: (var-get certificate-counter),
    critical-violations: (var-get critical-violations-reported),
    monitoring-enabled: (var-get global-monitoring-enabled)
  }
)
