;; title: tech-stack-decision-infinite-loop
;; version: 1.0.0
;; summary: Smart contract for tracking endless technology stack decision cycles
;; description: This contract monitors technology evaluation sessions, comparison patterns,
;; and decision paralysis to help developers understand their procrastination in tech selection.

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_SESSION_NOT_FOUND (err u201))
(define-constant ERR_INVALID_SESSION_ID (err u202))
(define-constant ERR_SESSION_ALREADY_DECIDED (err u203))
(define-constant ERR_MAX_TECHNOLOGIES_REACHED (err u204))
(define-constant ERR_MAX_CRITERIA_REACHED (err u205))
(define-constant ERR_TECHNOLOGY_NOT_FOUND (err u206))
(define-constant ERR_INVALID_RATING (err u207))

;; data maps
(define-map evaluation-sessions
  { session-id: uint }
  {
    user-principal: principal,
    session-name: (string-ascii 100),
    start-date: uint,
    project-type: (string-ascii 50),
    decision-date: (optional uint),
    final-choice: (optional (string-ascii 50)),
    comparison-count: uint,
    duration-days: uint,
    status: (string-ascii 20),
    switch-from: (optional (string-ascii 50))
  }
)

(define-map session-technologies
  { session-id: uint, tech-name: (string-ascii 50) }
  {
    consideration-date: uint,
    pros-count: uint,
    cons-count: uint,
    overall-rating: uint,
    research-time: uint,
    tutorial-attempts: uint,
    github-stars-checked: bool
  }
)

(define-map evaluation-criteria
  { session-id: uint, criteria-id: uint }
  {
    criteria-name: (string-ascii 100),
    weight: uint,
    description: (string-ascii 200)
  }
)

(define-map technology-comparisons
  { session-id: uint, tech-a: (string-ascii 50), tech-b: (string-ascii 50) }
  {
    comparison-date: uint,
    winner: (optional (string-ascii 50)),
    comparison-notes: (string-ascii 500),
    time-spent-minutes: uint
  }
)

(define-map user-decision-patterns
  { user: principal }
  {
    total-sessions: uint,
    completed-decisions: uint,
    abandoned-sessions: uint,
    average-decision-time: uint,
    most-compared-tech: (string-ascii 50),
    decision-switches: uint,
    total-research-time: uint
  }
)

(define-map technology-popularity
  { tech-name: (string-ascii 50) }
  {
    consideration-count: uint,
    selection-count: uint,
    average-rating: uint,
    abandonment-count: uint
  }
)

;; data variables
(define-data-var next-session-id uint u1)
(define-data-var next-criteria-id uint u1)
(define-data-var total-sessions uint u0)
(define-data-var total-decisions-made uint u0)

;; private functions
(define-private (calculate-session-duration (start-date uint) (end-date uint))
  (if (> end-date start-date)
    (- end-date start-date)
    u0
  )
)

(define-private (update-technology-stats (tech-name (string-ascii 50)) (action (string-ascii 20)))
  (let ((current-stats (default-to
                         { consideration-count: u0, selection-count: u0, average-rating: u0, abandonment-count: u0 }
                         (map-get? technology-popularity { tech-name: tech-name }))))
    (map-set technology-popularity
      { tech-name: tech-name }
      (if (is-eq action "consider")
        (merge current-stats { consideration-count: (+ (get consideration-count current-stats) u1) })
        (if (is-eq action "select")
          (merge current-stats { selection-count: (+ (get selection-count current-stats) u1) })
          (merge current-stats { abandonment-count: (+ (get abandonment-count current-stats) u1) })
        )
      )
    )
  )
)

(define-private (is-session-owner (session-id uint) (user principal))
  (match (map-get? evaluation-sessions { session-id: session-id })
    session-data (is-eq (get user-principal session-data) user)
    false
  )
)

(define-private (calculate-average-rating (total-rating uint) (count uint))
  (if (> count u0)
    (/ total-rating count)
    u0
  )
)

;; public functions
(define-public (start-evaluation-session
                (session-name (string-ascii 100))
                (project-type (string-ascii 50))
                (switching-from (optional (string-ascii 50))))
  (let ((session-id (var-get next-session-id)))
    (asserts! (> (len session-name) u0) ERR_INVALID_SESSION_ID)
    (asserts! (> (len project-type) u0) ERR_INVALID_SESSION_ID)
    
    ;; Create evaluation session
    (map-set evaluation-sessions
      { session-id: session-id }
      {
        user-principal: tx-sender,
        session-name: session-name,
        start-date: stacks-block-height,
        project-type: project-type,
        decision-date: none,
        final-choice: none,
        comparison-count: u0,
        duration-days: u0,
        status: "active",
        switch-from: switching-from
      }
    )
    
    ;; Update user patterns
    (let ((current-patterns (default-to
                              { total-sessions: u0, completed-decisions: u0, abandoned-sessions: u0,
                                average-decision-time: u0, most-compared-tech: "",
                                decision-switches: u0, total-research-time: u0 }
                              (map-get? user-decision-patterns { user: tx-sender }))))
      (map-set user-decision-patterns
        { user: tx-sender }
        (merge current-patterns
          {
            total-sessions: (+ (get total-sessions current-patterns) u1),
            decision-switches: (if (is-some switching-from)
                                 (+ (get decision-switches current-patterns) u1)
                                 (get decision-switches current-patterns))
          }
        )
      )
    )
    
    ;; Increment counters
    (var-set next-session-id (+ session-id u1))
    (var-set total-sessions (+ (var-get total-sessions) u1))
    
    (ok session-id)
  )
)

(define-public (add-technology-for-consideration
                (session-id uint)
                (tech-name (string-ascii 50))
                (initial-rating uint)
                (research-time uint))
  (let ((session-data (unwrap! (map-get? evaluation-sessions { session-id: session-id }) ERR_SESSION_NOT_FOUND)))
    (asserts! (is-session-owner session-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status session-data) "active") ERR_SESSION_ALREADY_DECIDED)
    (asserts! (<= initial-rating u10) ERR_INVALID_RATING)
    (asserts! (> (len tech-name) u0) ERR_INVALID_SESSION_ID)
    
    ;; Add technology to consideration
    (map-set session-technologies
      { session-id: session-id, tech-name: tech-name }
      {
        consideration-date: stacks-block-height,
        pros-count: u0,
        cons-count: u0,
        overall-rating: initial-rating,
        research-time: research-time,
        tutorial-attempts: u0,
        github-stars-checked: false
      }
    )
    
    ;; Update technology popularity stats
    (update-technology-stats tech-name "consider")
    
    (ok true)
  )
)

(define-public (add-comparison-criteria
                (session-id uint)
                (criteria-name (string-ascii 100))
                (weight uint)
                (description (string-ascii 200)))
  (let ((session-data (unwrap! (map-get? evaluation-sessions { session-id: session-id }) ERR_SESSION_NOT_FOUND))
        (criteria-id (var-get next-criteria-id)))
    (asserts! (is-session-owner session-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status session-data) "active") ERR_SESSION_ALREADY_DECIDED)
    (asserts! (<= weight u10) ERR_INVALID_RATING)
    (asserts! (> (len criteria-name) u0) ERR_INVALID_SESSION_ID)
    
    ;; Add evaluation criteria
    (map-set evaluation-criteria
      { session-id: session-id, criteria-id: criteria-id }
      {
        criteria-name: criteria-name,
        weight: weight,
        description: description
      }
    )
    
    (var-set next-criteria-id (+ criteria-id u1))
    (ok criteria-id)
  )
)

(define-public (record-technology-comparison
                (session-id uint)
                (tech-a (string-ascii 50))
                (tech-b (string-ascii 50))
                (winner (optional (string-ascii 50)))
                (time-spent uint)
                (notes (string-ascii 500)))
  (let ((session-data (unwrap! (map-get? evaluation-sessions { session-id: session-id }) ERR_SESSION_NOT_FOUND)))
    (asserts! (is-session-owner session-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status session-data) "active") ERR_SESSION_ALREADY_DECIDED)
    (asserts! (not (is-eq tech-a tech-b)) ERR_INVALID_SESSION_ID)
    
    ;; Record comparison
    (map-set technology-comparisons
      { session-id: session-id, tech-a: tech-a, tech-b: tech-b }
      {
        comparison-date: stacks-block-height,
        winner: winner,
        comparison-notes: notes,
        time-spent-minutes: time-spent
      }
    )
    
    ;; Update session comparison count
    (map-set evaluation-sessions
      { session-id: session-id }
      (merge session-data
        { comparison-count: (+ (get comparison-count session-data) u1) }
      )
    )
    
    (ok true)
  )
)

(define-public (finalize-decision
                (session-id uint)
                (final-choice (string-ascii 50))
                (decision-notes (string-ascii 500)))
  (let ((session-data (unwrap! (map-get? evaluation-sessions { session-id: session-id }) ERR_SESSION_NOT_FOUND)))
    (asserts! (is-session-owner session-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status session-data) "active") ERR_SESSION_ALREADY_DECIDED)
    (asserts! (> (len final-choice) u0) ERR_INVALID_SESSION_ID)
    
    ;; Finalize the decision
    (let ((duration (calculate-session-duration (get start-date session-data) stacks-block-height)))
      (map-set evaluation-sessions
        { session-id: session-id }
        (merge session-data
          {
            decision-date: (some stacks-block-height),
            final-choice: (some final-choice),
            duration-days: duration,
            status: "completed"
          }
        )
      )
      
      ;; Update user completion stats
      (let ((current-patterns (unwrap! (map-get? user-decision-patterns { user: tx-sender }) ERR_SESSION_NOT_FOUND)))
        (map-set user-decision-patterns
          { user: tx-sender }
          (merge current-patterns
            {
              completed-decisions: (+ (get completed-decisions current-patterns) u1),
              average-decision-time: (calculate-average-rating
                                       (+ (* (get average-decision-time current-patterns)
                                             (get completed-decisions current-patterns))
                                          duration)
                                       (+ (get completed-decisions current-patterns) u1))
            }
          )
        )
      )
      
      ;; Update technology selection stats
      (update-technology-stats final-choice "select")
      (var-set total-decisions-made (+ (var-get total-decisions-made) u1))
      
      (ok true)
    )
  )
)

;; read only functions
(define-read-only (get-evaluation-session (session-id uint))
  (map-get? evaluation-sessions { session-id: session-id })
)

(define-read-only (get-session-technology (session-id uint) (tech-name (string-ascii 50)))
  (map-get? session-technologies { session-id: session-id, tech-name: tech-name })
)

(define-read-only (get-user-decision-patterns (user principal))
  (map-get? user-decision-patterns { user: user })
)

(define-read-only (get-technology-popularity (tech-name (string-ascii 50)))
  (map-get? technology-popularity { tech-name: tech-name })
)

(define-read-only (get-comparison-result (session-id uint) (tech-a (string-ascii 50)) (tech-b (string-ascii 50)))
  (map-get? technology-comparisons { session-id: session-id, tech-a: tech-a, tech-b: tech-b })
)

(define-read-only (get-total-sessions)
  (var-get total-sessions)
)

(define-read-only (get-total-decisions)
  (var-get total-decisions-made)
)

(define-read-only (calculate-user-decision-rate (user principal))
  (match (map-get? user-decision-patterns { user: user })
    patterns (if (> (get total-sessions patterns) u0)
               (/ (* (get completed-decisions patterns) u100)
                  (get total-sessions patterns))
               u0)
    u0
  )
)
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

