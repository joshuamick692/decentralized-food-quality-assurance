;; Quality Testing Coordinator Contract
;; Coordinates food quality testing and safety inspections, manages testing protocols,
;; tracks quality results, ensures compliance standards, and maintains food safety
;; throughout the entire supply chain process

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u300))
(define-constant ERR-INVALID-PRODUCT (err u301))
(define-constant ERR-INVALID-TEST (err u302))
(define-constant ERR-INSUFFICIENT-RESULTS (err u303))
(define-constant ERR-QUALITY-FAILURE (err u304))
(define-constant ERR-EXPIRED-PRODUCT (err u305))
(define-constant ERR-INVALID-LABORATORY (err u306))
(define-constant MAX-PRODUCTS u100000)
(define-constant MAX-TEST-RESULTS u50)
(define-constant MIN-QUALITY-SCORE u70)
(define-constant MAX-SHELF-LIFE-DAYS u365)
(define-constant CRITICAL-CONTAMINATION-THRESHOLD u5)

;; Data Maps and Variables
(define-map food-products
  { product-id: uint }
  {
    name: (string-ascii 64),
    category: uint,
    manufacturer: (string-ascii 64),
    production-date: uint,
    expiry-date: uint,
    batch-number: (string-ascii 32),
    origin-location: (string-ascii 64),
    current-quality-score: uint,
    safety-status: (string-ascii 16),
    testing-required: bool,
    registered-by: principal
  }
)

(define-map testing-protocols
  { protocol-id: uint }
  {
    name: (string-ascii 64),
    description: (string-ascii 256),
    test-categories: (list 10 uint),
    required-frequency: uint,
    minimum-standards: (list 10 uint),
    laboratory-requirements: (string-ascii 128),
    regulatory-standard: (string-ascii 32),
    active-status: bool
  }
)

(define-map test-results
  { result-id: uint }
  {
    product-id: uint,
    protocol-id: uint,
    laboratory-id: uint,
    test-date: uint,
    test-type: uint,
    test-values: (list 20 uint),
    pass-fail-status: bool,
    contamination-detected: bool,
    pathogen-results: (list 5 uint),
    chemical-analysis: (list 10 uint),
    verified-by: principal,
    certification-level: uint
  }
)

(define-map certified-laboratories
  { lab-id: uint }
  {
    name: (string-ascii 64),
    accreditation-number: (string-ascii 32),
    certifications: (list 10 uint),
    testing-capabilities: (list 15 uint),
    location: (string-ascii 64),
    contact-info: (string-ascii 128),
    active-status: bool,
    quality-rating: uint
  }
)

(define-map quality-assessments
  { product-id: uint, assessment-date: uint }
  {
    overall-score: uint,
    microbiological-score: uint,
    chemical-score: uint,
    physical-score: uint,
    nutritional-score: uint,
    sensory-score: uint,
    shelf-life-remaining: uint,
    safety-classification: (string-ascii 16),
    recommendations: (string-ascii 256)
  }
)

(define-map supply-chain-tracking
  { product-id: uint, checkpoint-id: uint }
  {
    location: (string-ascii 64),
    timestamp: uint,
    temperature: uint,
    humidity: uint,
    handling-conditions: (string-ascii 64),
    quality-check-performed: bool,
    inspector-id: uint,
    notes: (string-ascii 256)
  }
)

(define-map testing-history
  { product-id: uint }
  {
    total-tests-conducted: uint,
    passed-tests: uint,
    failed-tests: uint,
    last-test-date: uint,
    next-required-test: uint,
    testing-frequency: uint,
    compliance-status: (string-ascii 16)
  }
)

(define-data-var product-counter uint u0)
(define-data-var test-result-counter uint u0)
(define-data-var protocol-counter uint u0)
(define-data-var laboratory-counter uint u0)
(define-data-var total-products-registered uint u0)
(define-data-var global-testing-enabled bool true)
(define-data-var contamination-alerts uint u0)

;; Private Functions
(define-private (is-authorized (user principal))
  (or (is-eq user CONTRACT-OWNER)
      (is-eq user tx-sender)
  )
)

(define-private (calculate-quality-score (microbiological uint) (chemical uint) (physical uint) (nutritional uint) (sensory uint))
  (/ (+ microbiological chemical physical nutritional sensory) u5)
)

(define-private (is-product-expired (expiry-date uint))
  (>= block-height expiry-date)
)

(define-private (detect-contamination (pathogen-results (list 5 uint)))
  (let ((contamination-count (len (filter is-contaminated pathogen-results))))
    (>= contamination-count CRITICAL-CONTAMINATION-THRESHOLD)
  )
)

(define-private (is-contaminated (value uint))
  (> value u0)
)

(define-private (validate-test-standards (test-values (list 20 uint)) (standards (list 10 uint)))
  (let ((validation-results (map compare-with-standard test-values standards)))
    (> (len (filter is-true validation-results)) u0)
  )
)

(define-private (compare-with-standard (value uint) (standard uint))
  (>= value standard)
)

(define-private (is-true (value bool))
  value
)

(define-private (update-testing-history (product-id uint) (test-passed bool))
  (let ((current-history (default-to 
                           { total-tests-conducted: u0, passed-tests: u0, failed-tests: u0, 
                             last-test-date: u0, next-required-test: u0, testing-frequency: u7, 
                             compliance-status: "pending" }
                           (map-get? testing-history { product-id: product-id })))
        (new-total (+ (get total-tests-conducted current-history) u1))
        (new-passed (if test-passed (+ (get passed-tests current-history) u1) (get passed-tests current-history)))
        (new-failed (if test-passed (get failed-tests current-history) (+ (get failed-tests current-history) u1))))
    (map-set testing-history
      { product-id: product-id }
      (merge current-history {
        total-tests-conducted: new-total,
        passed-tests: new-passed,
        failed-tests: new-failed,
        last-test-date: block-height,
        next-required-test: (+ block-height (get testing-frequency current-history)),
        compliance-status: (if test-passed "compliant" "non-compliant")
      })
    )
    (ok true)
  )
)

;; Public Functions

;; Register a new food product for quality testing
(define-public (register-food-product (product-id uint) (name (string-ascii 64)) (category uint) (manufacturer (string-ascii 64)) (production-date uint) (expiry-date uint) (batch-number (string-ascii 32)))
  (begin
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (< product-id MAX-PRODUCTS) ERR-INVALID-PRODUCT)
    (asserts! (is-none (map-get? food-products { product-id: product-id })) ERR-INVALID-PRODUCT)
    (asserts! (> expiry-date production-date) ERR-EXPIRED-PRODUCT)
    (map-set food-products
      { product-id: product-id }
      {
        name: name,
        category: category,
        manufacturer: manufacturer,
        production-date: production-date,
        expiry-date: expiry-date,
        batch-number: batch-number,
        origin-location: "unknown",
        current-quality-score: u100,
        safety-status: "pending",
        testing-required: true,
        registered-by: tx-sender
      }
    )
    (var-set total-products-registered (+ (var-get total-products-registered) u1))
    (var-set product-counter (+ (var-get product-counter) u1))
    (ok product-id)
  )
)

;; Register a certified testing laboratory
(define-public (register-laboratory (lab-id uint) (name (string-ascii 64)) (accreditation (string-ascii 32)) (certifications (list 10 uint)) (capabilities (list 15 uint)))
  (begin
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? certified-laboratories { lab-id: lab-id })) ERR-INVALID-LABORATORY)
    (map-set certified-laboratories
      { lab-id: lab-id }
      {
        name: name,
        accreditation-number: accreditation,
        certifications: certifications,
        testing-capabilities: capabilities,
        location: "not-specified",
        contact-info: "pending",
        active-status: true,
        quality-rating: u90
      }
    )
    (var-set laboratory-counter (+ (var-get laboratory-counter) u1))
    (ok lab-id)
  )
)

;; Create a new testing protocol
(define-public (create-testing-protocol (protocol-id uint) (name (string-ascii 64)) (description (string-ascii 256)) (test-categories (list 10 uint)) (standards (list 10 uint)))
  (begin
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? testing-protocols { protocol-id: protocol-id })) ERR-INVALID-TEST)
    (map-set testing-protocols
      { protocol-id: protocol-id }
      {
        name: name,
        description: description,
        test-categories: test-categories,
        required-frequency: u7, ;; Weekly by default
        minimum-standards: standards,
        laboratory-requirements: "certified-lab-required",
        regulatory-standard: "FDA-approved",
        active-status: true
      }
    )
    (var-set protocol-counter (+ (var-get protocol-counter) u1))
    (ok protocol-id)
  )
)

;; Submit test results for a food product
(define-public (submit-test-results (product-id uint) (protocol-id uint) (lab-id uint) (test-values (list 20 uint)) (pathogen-results (list 5 uint)) (chemical-analysis (list 10 uint)))
  (let ((product (map-get? food-products { product-id: product-id }))
        (protocol (map-get? testing-protocols { protocol-id: protocol-id }))
        (laboratory (map-get? certified-laboratories { lab-id: lab-id }))
        (result-id (+ (var-get test-result-counter) u1)))
    (asserts! (is-some product) ERR-INVALID-PRODUCT)
    (asserts! (is-some protocol) ERR-INVALID-TEST)
    (asserts! (is-some laboratory) ERR-INVALID-LABORATORY)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (not (is-product-expired (get expiry-date (unwrap-panic product)))) ERR-EXPIRED-PRODUCT)
    
    (let ((contamination-detected (detect-contamination pathogen-results))
          (standards-met (validate-test-standards test-values (get minimum-standards (unwrap-panic protocol))))
          (test-passed (and standards-met (not contamination-detected))))
      
      (map-set test-results
        { result-id: result-id }
        {
          product-id: product-id,
          protocol-id: protocol-id,
          laboratory-id: lab-id,
          test-date: block-height,
          test-type: u1, ;; General quality test
          test-values: test-values,
          pass-fail-status: test-passed,
          contamination-detected: contamination-detected,
          pathogen-results: pathogen-results,
          chemical-analysis: chemical-analysis,
          verified-by: tx-sender,
          certification-level: u1
        }
      )
      
      ;; Update contamination alerts if needed
      (if contamination-detected
        (var-set contamination-alerts (+ (var-get contamination-alerts) u1))
        true
      )
      
      ;; Update product safety status
      (map-set food-products
        { product-id: product-id }
        (merge (unwrap-panic product) {
          safety-status: (if test-passed "safe" "unsafe"),
          testing-required: false
        })
      )
      
      ;; Update testing history
      (unwrap-panic (update-testing-history product-id test-passed))
      
      (var-set test-result-counter result-id)
      (ok result-id)
    )
  )
)

;; Calculate comprehensive quality score for a product
(define-public (calculate-comprehensive-quality-score (product-id uint) (microbiological uint) (chemical uint) (physical uint) (nutritional uint) (sensory uint))
  (let ((product (map-get? food-products { product-id: product-id })))
    (asserts! (is-some product) ERR-INVALID-PRODUCT)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (let ((overall-score (calculate-quality-score microbiological chemical physical nutritional sensory))
          (shelf-life-remaining (- (get expiry-date (unwrap-panic product)) block-height)))
      (asserts! (>= overall-score MIN-QUALITY-SCORE) ERR-QUALITY-FAILURE)
      (map-set quality-assessments
        { product-id: product-id, assessment-date: block-height }
        {
          overall-score: overall-score,
          microbiological-score: microbiological,
          chemical-score: chemical,
          physical-score: physical,
          nutritional-score: nutritional,
          sensory-score: sensory,
          shelf-life-remaining: shelf-life-remaining,
          safety-classification: (if (>= overall-score u90) "excellent" "acceptable"),
          recommendations: "continue-monitoring"
        }
      )
      ;; Update product quality score
      (map-set food-products
        { product-id: product-id }
        (merge (unwrap-panic product) { current-quality-score: overall-score })
      )
      (ok overall-score)
    )
  )
)

;; Record supply chain checkpoint
(define-public (record-supply-chain-checkpoint (product-id uint) (checkpoint-id uint) (location (string-ascii 64)) (temperature uint) (humidity uint) (inspector-id uint))
  (let ((product (map-get? food-products { product-id: product-id })))
    (asserts! (is-some product) ERR-INVALID-PRODUCT)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (map-set supply-chain-tracking
      { product-id: product-id, checkpoint-id: checkpoint-id }
      {
        location: location,
        timestamp: block-height,
        temperature: temperature,
        humidity: humidity,
        handling-conditions: "standard",
        quality-check-performed: true,
        inspector-id: inspector-id,
        notes: "checkpoint-recorded"
      }
    )
    (ok checkpoint-id)
  )
)

;; Update product expiry and safety status
(define-public (update-product-safety-status (product-id uint) (new-status (string-ascii 16)) (extend-expiry uint))
  (let ((product (map-get? food-products { product-id: product-id })))
    (asserts! (is-some product) ERR-INVALID-PRODUCT)
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (let ((updated-product (merge (unwrap-panic product) {
            safety-status: new-status,
            expiry-date: (+ (get expiry-date (unwrap-panic product)) extend-expiry)
          })))
      (map-set food-products { product-id: product-id } updated-product)
      (ok new-status)
    )
  )
)

;; Batch quality assessment for multiple products
(define-public (batch-quality-assessment (product-ids (list 10 uint)) (assessment-scores (list 10 uint)))
  (begin
    (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
    (asserts! (var-get global-testing-enabled) ERR-UNAUTHORIZED)
    ;; Simple batch processing - in real implementation would iterate through lists
    (ok "batch-assessment-completed")
  )
)

;; Read-only Functions

;; Get food product information
(define-read-only (get-food-product (product-id uint))
  (map-get? food-products { product-id: product-id })
)

;; Get test results
(define-read-only (get-test-results (result-id uint))
  (map-get? test-results { result-id: result-id })
)

;; Get testing protocol
(define-read-only (get-testing-protocol (protocol-id uint))
  (map-get? testing-protocols { protocol-id: protocol-id })
)

;; Get laboratory information
(define-read-only (get-laboratory-info (lab-id uint))
  (map-get? certified-laboratories { lab-id: lab-id })
)

;; Get quality assessment
(define-read-only (get-quality-assessment (product-id uint) (assessment-date uint))
  (map-get? quality-assessments { product-id: product-id, assessment-date: assessment-date })
)

;; Get supply chain tracking
(define-read-only (get-supply-chain-data (product-id uint) (checkpoint-id uint))
  (map-get? supply-chain-tracking { product-id: product-id, checkpoint-id: checkpoint-id })
)

;; Get testing history
(define-read-only (get-testing-history (product-id uint))
  (map-get? testing-history { product-id: product-id })
)

;; Get testing statistics
(define-read-only (get-testing-stats)
  {
    total-products: (var-get total-products-registered),
    total-test-results: (var-get test-result-counter),
    total-protocols: (var-get protocol-counter),
    total-laboratories: (var-get laboratory-counter),
    contamination-alerts: (var-get contamination-alerts),
    testing-enabled: (var-get global-testing-enabled)
  }
)
