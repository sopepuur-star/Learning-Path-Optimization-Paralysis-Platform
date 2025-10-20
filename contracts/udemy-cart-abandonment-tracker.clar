;; title: udemy-cart-abandonment-tracker
;; version: 1.0.0
;; summary: Smart contract for tracking Udemy course purchase and abandonment patterns
;; description: This contract monitors course purchases, progress tracking, and abandonment analytics
;; to help users understand their learning procrastination behaviors.

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_COURSE_NOT_FOUND (err u101))
(define-constant ERR_INVALID_PROGRESS (err u102))
(define-constant ERR_COURSE_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_COURSE_ID (err u104))
(define-constant ERR_COURSE_ALREADY_COMPLETED (err u105))

;; data maps
(define-map courses
  { course-id: uint }
  {
    user-principal: principal,
    course-name: (string-ascii 100),
    purchase-date: uint,
    purchase-price: uint,
    category: (string-ascii 50),
    progress-percentage: uint,
    completion-status: (string-ascii 20),
    abandonment-date: (optional uint),
    last-activity: uint,
    total-duration: uint,
    time-spent: uint
  }
)

(define-map user-stats
  { user: principal }
  {
    total-courses: uint,
    completed-courses: uint,
    abandoned-courses: uint,
    total-spent: uint,
    average-progress: uint,
    last-purchase: uint
  }
)

(define-map course-categories
  { category: (string-ascii 50) }
  {
    total-courses: uint,
    completion-rate: uint,
    average-abandonment-time: uint
  }
)

;; data variables
(define-data-var next-course-id uint u1)
(define-data-var total-courses uint u0)
(define-data-var total-users uint u0)

;; private functions
(define-private (calculate-completion-rate (completed uint) (total uint))
  (if (> total u0)
    (/ (* completed u100) total)
    u0
  )
)

(define-private (update-category-stats (category (string-ascii 50)) (is-completion bool))
  (let ((current-stats (default-to 
                         { total-courses: u0, completion-rate: u0, average-abandonment-time: u0 }
                         (map-get? course-categories { category: category }))))
    (map-set course-categories
      { category: category }
      (merge current-stats
        { total-courses: (+ (get total-courses current-stats) u1) }
      )
    )
  )
)

(define-private (is-course-owner (course-id uint) (user principal))
  (match (map-get? courses { course-id: course-id })
    course-data (is-eq (get user-principal course-data) user)
    false
  )
)

;; public functions
(define-public (register-course 
                (course-name (string-ascii 100))
                (purchase-price uint)
                (category (string-ascii 50))
                (total-duration uint))
  (let ((course-id (var-get next-course-id))
        (current-block-height stacks-block-height))
    (asserts! (> (len course-name) u0) ERR_INVALID_COURSE_ID)
    (asserts! (> total-duration u0) ERR_INVALID_COURSE_ID)
    
    ;; Create course entry
    (map-set courses
      { course-id: course-id }
      {
        user-principal: tx-sender,
        course-name: course-name,
        purchase-date: current-block-height,
        purchase-price: purchase-price,
        category: category,
        progress-percentage: u0,
        completion-status: "enrolled",
        abandonment-date: none,
        last-activity: current-block-height,
        total-duration: total-duration,
        time-spent: u0
      }
    )
    
    ;; Update user stats
    (let ((current-user-stats (default-to
                                { total-courses: u0, completed-courses: u0, abandoned-courses: u0,
                                  total-spent: u0, average-progress: u0, last-purchase: u0 }
                                (map-get? user-stats { user: tx-sender }))))
      (map-set user-stats
        { user: tx-sender }
        (merge current-user-stats
          {
            total-courses: (+ (get total-courses current-user-stats) u1),
            total-spent: (+ (get total-spent current-user-stats) purchase-price),
            last-purchase: current-block-height
          }
        )
      )
    )
    
    ;; Update category stats
    (update-category-stats category false)
    
    ;; Increment counters
    (var-set next-course-id (+ course-id u1))
    (var-set total-courses (+ (var-get total-courses) u1))
    
    (ok course-id)
  )
)

(define-public (update-progress (course-id uint) (progress uint) (time-spent uint))
  (let ((course-data (unwrap! (map-get? courses { course-id: course-id }) ERR_COURSE_NOT_FOUND)))
    (asserts! (is-course-owner course-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (<= progress u100) ERR_INVALID_PROGRESS)
    
    ;; Update course progress
    (map-set courses
      { course-id: course-id }
      (merge course-data
        {
          progress-percentage: progress,
          last-activity: stacks-block-height,
          time-spent: time-spent,
          completion-status: (if (>= progress u100) "completed" "in-progress")
        }
      )
    )
    
    ;; If course is completed, update completion stats
    (if (>= progress u100)
      (let ((current-user-stats (unwrap! (map-get? user-stats { user: tx-sender }) ERR_COURSE_NOT_FOUND)))
        (map-set user-stats
          { user: tx-sender }
          (merge current-user-stats
            { completed-courses: (+ (get completed-courses current-user-stats) u1) }
          )
        )
        (update-category-stats (get category course-data) true)
      )
      true
    )
    
    (ok true)
  )
)

(define-public (mark-abandoned (course-id uint) (reason (string-ascii 100)))
  (let ((course-data (unwrap! (map-get? courses { course-id: course-id }) ERR_COURSE_NOT_FOUND)))
    (asserts! (is-course-owner course-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq (get completion-status course-data) "completed")) ERR_COURSE_ALREADY_COMPLETED)
    
    ;; Mark course as abandoned
    (map-set courses
      { course-id: course-id }
      (merge course-data
        {
          completion-status: "abandoned",
          abandonment-date: (some stacks-block-height),
          last-activity: stacks-block-height
        }
      )
    )
    
    ;; Update user abandonment stats
    (let ((current-user-stats (unwrap! (map-get? user-stats { user: tx-sender }) ERR_COURSE_NOT_FOUND)))
      (map-set user-stats
        { user: tx-sender }
        (merge current-user-stats
          { abandoned-courses: (+ (get abandoned-courses current-user-stats) u1) }
        )
      )
    )
    
    (ok true)
  )
)

;; read only functions
(define-read-only (get-course (course-id uint))
  (map-get? courses { course-id: course-id })
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-stats { user: user })
)

(define-read-only (get-category-stats (category (string-ascii 50)))
  (map-get? course-categories { category: category })
)

(define-read-only (get-user-completion-rate (user principal))
  (match (map-get? user-stats { user: user })
    stats (calculate-completion-rate 
            (get completed-courses stats) 
            (get total-courses stats))
    u0
  )
)

(define-read-only (get-total-courses)
  (var-get total-courses)
)

(define-read-only (get-next-course-id)
  (var-get next-course-id)
)

(define-read-only (calculate-abandonment-rate (user principal))
  (match (map-get? user-stats { user: user })
    stats (calculate-completion-rate
            (get abandoned-courses stats)
            (get total-courses stats))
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

