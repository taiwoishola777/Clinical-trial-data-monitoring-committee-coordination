;; DMC Coordinator Contract
;; Manages Data Monitoring Committee activities for clinical trial oversight

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-not-member (err u106))

;; Data Variables
(define-data-var committee-id-nonce uint u0)
(define-data-var meeting-id-nonce uint u0)
(define-data-var report-id-nonce uint u0)
(define-data-var recommendation-id-nonce uint u0)
(define-data-var action-id-nonce uint u0)

;; Committee Structure
(define-map committees
  { committee-id: uint }
  {
    trial-identifier: (string-ascii 50),
    committee-name: (string-ascii 100),
    chair: principal,
    total-members: uint,
    established-at: uint,
    status: (string-ascii 20),
    meetings-held: uint
  }
)

;; Committee Members
(define-map committee-members
  { committee-id: uint, member-address: principal }
  {
    member-name: (string-ascii 100),
    role: (string-ascii 50),
    joined-at: uint,
    active: bool,
    votes-cast: uint
  }
)

;; Meeting Records
(define-map meetings
  { meeting-id: uint }
  {
    committee-id: uint,
    scheduled-time: uint,
    agenda: (string-ascii 200),
    meeting-type: (string-ascii 50),
    status: (string-ascii 20),
    attendees-count: uint,
    created-by: principal,
    completed-at: (optional uint)
  }
)

;; Meeting Attendance
(define-map meeting-attendance
  { meeting-id: uint, member-address: principal }
  {
    attended: bool,
    recorded-at: uint,
    notes: (string-ascii 100)
  }
)

;; Safety Reports
(define-map safety-reports
  { report-id: uint }
  {
    committee-id: uint,
    meeting-id: uint,
    report-title: (string-ascii 150),
    adverse-events-count: uint,
    severity-level: (string-ascii 20),
    submitted-by: principal,
    submitted-at: uint,
    reviewed: bool,
    review-date: (optional uint)
  }
)

;; Recommendations
(define-map recommendations
  { recommendation-id: uint }
  {
    committee-id: uint,
    meeting-id: uint,
    recommendation-text: (string-ascii 250),
    recommendation-type: (string-ascii 50),
    urgency: (string-ascii 20),
    issued-at: uint,
    issued-by: principal,
    implementation-status: (string-ascii 20),
    votes-for: uint,
    votes-against: uint
  }
)

;; Action Items
(define-map action-items
  { action-id: uint }
  {
    recommendation-id: uint,
    committee-id: uint,
    action-description: (string-ascii 200),
    assigned-to: principal,
    due-date: uint,
    priority: (string-ascii 20),
    status: (string-ascii 20),
    created-at: uint,
    completed-at: (optional uint)
  }
)

;; Votes on Recommendations
(define-map recommendation-votes
  { recommendation-id: uint, voter: principal }
  {
    vote: bool,
    voted-at: uint,
    comment: (string-ascii 150)
  }
)

;; Private Functions

(define-private (is-committee-chair (committee-id uint) (caller principal))
  (match (map-get? committees { committee-id: committee-id })
    committee (is-eq (get chair committee) caller)
    false
  )
)

(define-private (is-committee-member (committee-id uint) (member principal))
  (match (map-get? committee-members { committee-id: committee-id, member-address: member })
    member-data (get active member-data)
    false
  )
)

(define-private (increment-committee-meetings (committee-id uint))
  (match (map-get? committees { committee-id: committee-id })
    committee
      (map-set committees
        { committee-id: committee-id }
        (merge committee { meetings-held: (+ (get meetings-held committee) u1) })
      )
    false
  )
)

;; Public Functions

;; Establish a new Data Monitoring Committee
(define-public (establish-committee (trial-id (string-ascii 50)) (name (string-ascii 100)) (chair principal) (member-count uint))
  (let
    (
      (new-committee-id (+ (var-get committee-id-nonce) u1))
    )
    (asserts! (> member-count u0) err-invalid-input)
    (var-set committee-id-nonce new-committee-id)
    (map-set committees
      { committee-id: new-committee-id }
      {
        trial-identifier: trial-id,
        committee-name: name,
        chair: chair,
        total-members: member-count,
        established-at: block-height,
        status: "active",
        meetings-held: u0
      }
    )
    (ok new-committee-id)
  )
)

;; Add committee member
(define-public (add-committee-member (committee-id uint) (member principal) (member-name (string-ascii 100)) (role (string-ascii 50)))
  (begin
    (asserts! (is-committee-chair committee-id tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? committees { committee-id: committee-id })) err-not-found)
    (map-set committee-members
      { committee-id: committee-id, member-address: member }
      {
        member-name: member-name,
        role: role,
        joined-at: block-height,
        active: true,
        votes-cast: u0
      }
    )
    (ok true)
  )
)

;; Schedule a committee meeting
(define-public (schedule-meeting (committee-id uint) (scheduled-time uint) (agenda (string-ascii 200)) (meeting-type (string-ascii 50)))
  (let
    (
      (new-meeting-id (+ (var-get meeting-id-nonce) u1))
    )
    (asserts! (or (is-committee-chair committee-id tx-sender) (is-committee-member committee-id tx-sender)) err-unauthorized)
    (asserts! (is-some (map-get? committees { committee-id: committee-id })) err-not-found)
    (var-set meeting-id-nonce new-meeting-id)
    (map-set meetings
      { meeting-id: new-meeting-id }
      {
        committee-id: committee-id,
        scheduled-time: scheduled-time,
        agenda: agenda,
        meeting-type: meeting-type,
        status: "scheduled",
        attendees-count: u0,
        created-by: tx-sender,
        completed-at: none
      }
    )
    (ok new-meeting-id)
  )
)

;; Record meeting attendance
(define-public (record-attendance (meeting-id uint) (member principal) (attended bool))
  (let
    (
      (meeting (unwrap! (map-get? meetings { meeting-id: meeting-id }) err-not-found))
      (committee-id (get committee-id meeting))
    )
    (asserts! (is-committee-member committee-id member) err-not-member)
    (asserts! (is-committee-chair committee-id tx-sender) err-unauthorized)
    (map-set meeting-attendance
      { meeting-id: meeting-id, member-address: member }
      {
        attended: attended,
        recorded-at: block-height,
        notes: ""
      }
    )
    (if attended
      (map-set meetings
        { meeting-id: meeting-id }
        (merge meeting { attendees-count: (+ (get attendees-count meeting) u1) })
      )
      true
    )
    (ok true)
  )
)

;; Submit safety report
(define-public (submit-safety-report 
    (committee-id uint) 
    (meeting-id uint) 
    (title (string-ascii 150)) 
    (ae-count uint) 
    (severity (string-ascii 20))
  )
  (let
    (
      (new-report-id (+ (var-get report-id-nonce) u1))
    )
    (asserts! (is-committee-member committee-id tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? committees { committee-id: committee-id })) err-not-found)
    (var-set report-id-nonce new-report-id)
    (map-set safety-reports
      { report-id: new-report-id }
      {
        committee-id: committee-id,
        meeting-id: meeting-id,
        report-title: title,
        adverse-events-count: ae-count,
        severity-level: severity,
        submitted-by: tx-sender,
        submitted-at: block-height,
        reviewed: false,
        review-date: none
      }
    )
    (ok new-report-id)
  )
)

;; Mark safety report as reviewed
(define-public (review-safety-report (report-id uint))
  (let
    (
      (report (unwrap! (map-get? safety-reports { report-id: report-id }) err-not-found))
      (committee-id (get committee-id report))
    )
    (asserts! (is-committee-chair committee-id tx-sender) err-unauthorized)
    (map-set safety-reports
      { report-id: report-id }
      (merge report { reviewed: true, review-date: (some block-height) })
    )
    (ok true)
  )
)

;; Issue recommendation
(define-public (issue-recommendation
    (committee-id uint)
    (meeting-id uint)
    (text (string-ascii 250))
    (rec-type (string-ascii 50))
    (urgency (string-ascii 20))
  )
  (let
    (
      (new-rec-id (+ (var-get recommendation-id-nonce) u1))
    )
    (asserts! (is-committee-member committee-id tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? committees { committee-id: committee-id })) err-not-found)
    (var-set recommendation-id-nonce new-rec-id)
    (map-set recommendations
      { recommendation-id: new-rec-id }
      {
        committee-id: committee-id,
        meeting-id: meeting-id,
        recommendation-text: text,
        recommendation-type: rec-type,
        urgency: urgency,
        issued-at: block-height,
        issued-by: tx-sender,
        implementation-status: "pending",
        votes-for: u0,
        votes-against: u0
      }
    )
    (ok new-rec-id)
  )
)

;; Vote on recommendation
(define-public (vote-on-recommendation (recommendation-id uint) (vote bool) (comment (string-ascii 150)))
  (let
    (
      (recommendation (unwrap! (map-get? recommendations { recommendation-id: recommendation-id }) err-not-found))
      (committee-id (get committee-id recommendation))
    )
    (asserts! (is-committee-member committee-id tx-sender) err-unauthorized)
    (asserts! (is-none (map-get? recommendation-votes { recommendation-id: recommendation-id, voter: tx-sender })) err-already-exists)
    
    (map-set recommendation-votes
      { recommendation-id: recommendation-id, voter: tx-sender }
      {
        vote: vote,
        voted-at: block-height,
        comment: comment
      }
    )
    
    (map-set recommendations
      { recommendation-id: recommendation-id }
      (if vote
        (merge recommendation { votes-for: (+ (get votes-for recommendation) u1) })
        (merge recommendation { votes-against: (+ (get votes-against recommendation) u1) })
      )
    )
    
    (match (map-get? committee-members { committee-id: committee-id, member-address: tx-sender })
      member
        (map-set committee-members
          { committee-id: committee-id, member-address: tx-sender }
          (merge member { votes-cast: (+ (get votes-cast member) u1) })
        )
      true
    )
    (ok true)
  )
)

;; Create action item
(define-public (create-action-item
    (recommendation-id uint)
    (description (string-ascii 200))
    (assignee principal)
    (due-date uint)
    (priority (string-ascii 20))
  )
  (let
    (
      (new-action-id (+ (var-get action-id-nonce) u1))
      (recommendation (unwrap! (map-get? recommendations { recommendation-id: recommendation-id }) err-not-found))
      (committee-id (get committee-id recommendation))
    )
    (asserts! (is-committee-chair committee-id tx-sender) err-unauthorized)
    (var-set action-id-nonce new-action-id)
    (map-set action-items
      { action-id: new-action-id }
      {
        recommendation-id: recommendation-id,
        committee-id: committee-id,
        action-description: description,
        assigned-to: assignee,
        due-date: due-date,
        priority: priority,
        status: "open",
        created-at: block-height,
        completed-at: none
      }
    )
    (ok new-action-id)
  )
)

;; Update action item status
(define-public (update-action-status (action-id uint) (new-status (string-ascii 20)))
  (let
    (
      (action (unwrap! (map-get? action-items { action-id: action-id }) err-not-found))
      (committee-id (get committee-id action))
    )
    (asserts! (or (is-eq tx-sender (get assigned-to action)) (is-committee-chair committee-id tx-sender)) err-unauthorized)
    (map-set action-items
      { action-id: action-id }
      (merge action 
        { 
          status: new-status,
          completed-at: (if (is-eq new-status "completed") (some block-height) none)
        }
      )
    )
    (ok true)
  )
)

;; Complete meeting
(define-public (complete-meeting (meeting-id uint))
  (let
    (
      (meeting (unwrap! (map-get? meetings { meeting-id: meeting-id }) err-not-found))
      (committee-id (get committee-id meeting))
    )
    (asserts! (is-committee-chair committee-id tx-sender) err-unauthorized)
    (map-set meetings
      { meeting-id: meeting-id }
      (merge meeting { status: "completed", completed-at: (some block-height) })
    )
    (increment-committee-meetings committee-id)
    (ok true)
  )
)

;; Update recommendation implementation status
(define-public (update-recommendation-status (recommendation-id uint) (new-status (string-ascii 20)))
  (let
    (
      (recommendation (unwrap! (map-get? recommendations { recommendation-id: recommendation-id }) err-not-found))
      (committee-id (get committee-id recommendation))
    )
    (asserts! (is-committee-chair committee-id tx-sender) err-unauthorized)
    (map-set recommendations
      { recommendation-id: recommendation-id }
      (merge recommendation { implementation-status: new-status })
    )
    (ok true)
  )
)

;; Update committee status
(define-public (update-committee-status (committee-id uint) (new-status (string-ascii 20)))
  (let
    (
      (committee (unwrap! (map-get? committees { committee-id: committee-id }) err-not-found))
    )
    (asserts! (is-committee-chair committee-id tx-sender) err-unauthorized)
    (map-set committees
      { committee-id: committee-id }
      (merge committee { status: new-status })
    )
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-committee (committee-id uint))
  (ok (map-get? committees { committee-id: committee-id }))
)

(define-read-only (get-committee-member (committee-id uint) (member principal))
  (ok (map-get? committee-members { committee-id: committee-id, member-address: member }))
)

(define-read-only (get-meeting (meeting-id uint))
  (ok (map-get? meetings { meeting-id: meeting-id }))
)

(define-read-only (get-meeting-attendance (meeting-id uint) (member principal))
  (ok (map-get? meeting-attendance { meeting-id: meeting-id, member-address: member }))
)

(define-read-only (get-safety-report (report-id uint))
  (ok (map-get? safety-reports { report-id: report-id }))
)

(define-read-only (get-recommendation (recommendation-id uint))
  (ok (map-get? recommendations { recommendation-id: recommendation-id }))
)

(define-read-only (get-action-item (action-id uint))
  (ok (map-get? action-items { action-id: action-id }))
)

(define-read-only (get-recommendation-vote (recommendation-id uint) (voter principal))
  (ok (map-get? recommendation-votes { recommendation-id: recommendation-id, voter: voter }))
)

(define-read-only (get-committee-id-nonce)
  (ok (var-get committee-id-nonce))
)

(define-read-only (get-meeting-id-nonce)
  (ok (var-get meeting-id-nonce))
)

(define-read-only (get-report-id-nonce)
  (ok (var-get report-id-nonce))
)

(define-read-only (get-recommendation-id-nonce)
  (ok (var-get recommendation-id-nonce))
)

(define-read-only (get-action-id-nonce)
  (ok (var-get action-id-nonce))
)

