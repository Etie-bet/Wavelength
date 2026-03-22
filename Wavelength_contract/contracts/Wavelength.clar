;; Wavelength
;; Podcast format and concept IP protection contract.
;; Protects show structure, segment formats, and creative concepts
;; against format cloning on the Stacks blockchain.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-OWNER              (err u100))
(define-constant ERR-NOT-AUTHORIZED         (err u101))
(define-constant ERR-ALREADY-REGISTERED     (err u102))
(define-constant ERR-NOT-FOUND              (err u103))
(define-constant ERR-INVALID-PARAMS         (err u104))
(define-constant ERR-ALREADY-LICENSED       (err u105))
(define-constant ERR-LICENSE-NOT-FOUND      (err u106))
(define-constant ERR-DISPUTE-EXISTS         (err u107))
(define-constant ERR-DISPUTE-NOT-FOUND      (err u108))
(define-constant ERR-DISPUTE-RESOLVED       (err u109))
(define-constant ERR-NOT-CLAIMANT           (err u110))
(define-constant ERR-EXPIRED               (err u111))
(define-constant ERR-TRANSFER-NOT-ALLOWED   (err u112))

;; Format status codes
(define-constant STATUS-ACTIVE     u1)
(define-constant STATUS-SUSPENDED  u2)
(define-constant STATUS-REVOKED    u3)

;; Dispute status codes
(define-constant DISPUTE-OPEN      u1)
(define-constant DISPUTE-UPHELD    u2)
(define-constant DISPUTE-DISMISSED u3)

;; License types
(define-constant LICENSE-EXCLUSIVE     u1)
(define-constant LICENSE-NON-EXCLUSIVE u2)
(define-constant LICENSE-LIMITED       u3)

;; Registration fee (in microSTX)
(define-constant REGISTRATION-FEE u5000000)   ;; 5 STX
(define-constant DISPUTE-FEE      u2000000)   ;; 2 STX

;; Blocks per year (~52560 blocks at ~10 min/block)
(define-constant BLOCKS-PER-YEAR u52560)

;; ============================================================
;; DATA MAPS & VARS
;; ============================================================

;; Global counters
(define-data-var next-format-id    uint u1)
(define-data-var next-license-id   uint u1)
(define-data-var next-dispute-id   uint u1)
(define-data-var total-formats     uint u0)
(define-data-var total-licenses    uint u0)
(define-data-var treasury-balance  uint u0)

;; Core format registration record
(define-map formats
  { format-id: uint }
  {
    owner:            principal,
    title:            (string-ascii 128),
    description:      (string-ascii 512),
    ;; SHA-256 hex digest of the full format document stored off-chain
    content-hash:     (string-ascii 64),
    ;; Category: "interview" | "narrative" | "panel" | "solo" | "hybrid" | "other"
    category:         (string-ascii 32),
    ;; Comma-separated list of segment type labels (e.g. "intro,story,interview,outro")
    segment-types:    (string-ascii 256),
    ;; Estimated typical episode duration in minutes
    episode-duration: uint,
    ;; Number of defined segments in the format
    segment-count:    uint,
    registered-at:    uint,
    updated-at:       uint,
    status:           uint,
    transferable:     bool,
    version:          uint
  }
)

;; Index: owner -> list of owned format IDs (up to 50 per owner)
(define-map owner-formats
  { owner: principal }
  { format-ids: (list 50 uint) }
)

;; Segment detail record - stores deeper metadata for each named segment
(define-map segments
  { format-id: uint, segment-index: uint }
  {
    name:        (string-ascii 64),
    description: (string-ascii 256),
    ;; "fixed" | "variable" | "optional"
    timing-type: (string-ascii 16),
    ;; Duration in seconds (0 = variable)
    duration-sec: uint,
    ;; SHA-256 hex digest of segment-specific concept notes
    concept-hash: (string-ascii 64)
  }
)

;; License records
(define-map licenses
  { license-id: uint }
  {
    format-id:     uint,
    licensor:      principal,
    licensee:      principal,
    license-type:  uint,
    ;; Block height at which license expires (0 = perpetual)
    expires-at:    uint,
    granted-at:    uint,
    ;; Agreed fee in microSTX (0 = gratis)
    fee-paid:      uint,
    ;; Permitted territory or platform description
    scope:         (string-ascii 128),
    active:        bool
  }
)

;; Index: format-id -> list of license IDs
(define-map format-licenses
  { format-id: uint }
  { license-ids: (list 100 uint) }
)

;; Dispute records
(define-map disputes
  { dispute-id: uint }
  {
    format-id:       uint,
    claimant:        principal,
    respondent:      principal,
    ;; SHA-256 hex digest of evidence document stored off-chain
    evidence-hash:   (string-ascii 64),
    description:     (string-ascii 512),
    filed-at:        uint,
    resolved-at:     uint,
    status:          uint,
    ;; Ruling notes recorded by contract owner (arbitrator)
    ruling-notes:    (string-ascii 256)
  }
)

;; Index: format-id -> list of dispute IDs
(define-map format-disputes
  { format-id: uint }
  { dispute-ids: (list 50 uint) }
)

;; Approved arbitrators (in addition to contract owner)
(define-map arbitrators
  { principal: principal }
  { active: bool, added-at: uint }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-arbitrator (addr principal))
  (default-to
    false
    (get active (map-get? arbitrators { principal: addr }))
  )
)

(define-private (is-format-owner (format-id uint) (addr principal))
  (match (map-get? formats { format-id: format-id })
    entry (is-eq (get owner entry) addr)
    false
  )
)

(define-private (get-next-format-id)
  (let ((id (var-get next-format-id)))
    (var-set next-format-id (+ id u1))
    id
  )
)

(define-private (get-next-license-id)
  (let ((id (var-get next-license-id)))
    (var-set next-license-id (+ id u1))
    id
  )
)

(define-private (get-next-dispute-id)
  (let ((id (var-get next-dispute-id)))
    (var-set next-dispute-id (+ id u1))
    id
  )
)

(define-private (append-to-owner-list (owner principal) (format-id uint))
  (let (
    (current (default-to { format-ids: (list) }
               (map-get? owner-formats { owner: owner })))
  )
    (map-set owner-formats
      { owner: owner }
      { format-ids: (unwrap-panic (as-max-len?
          (append (get format-ids current) format-id)
          u50)) }
    )
  )
)

(define-private (append-to-format-license-list (format-id uint) (license-id uint))
  (let (
    (current (default-to { license-ids: (list) }
               (map-get? format-licenses { format-id: format-id })))
  )
    (map-set format-licenses
      { format-id: format-id }
      { license-ids: (unwrap-panic (as-max-len?
          (append (get license-ids current) license-id)
          u100)) }
    )
  )
)

(define-private (append-to-format-dispute-list (format-id uint) (dispute-id uint))
  (let (
    (current (default-to { dispute-ids: (list) }
               (map-get? format-disputes { format-id: format-id })))
  )
    (map-set format-disputes
      { format-id: format-id }
      { dispute-ids: (unwrap-panic (as-max-len?
          (append (get dispute-ids current) dispute-id)
          u50)) }
    )
  )
)

(define-private (validate-content-hash (hash (string-ascii 64)))
  (is-eq (len hash) u64)
)

(define-private (format-is-active (format-id uint))
  (match (map-get? formats { format-id: format-id })
    entry (is-eq (get status entry) STATUS-ACTIVE)
    false
  )
)

;; ============================================================
;; ADMINISTRATIVE FUNCTIONS
;; ============================================================

;; Add a trusted arbitrator
(define-public (add-arbitrator (addr principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (map-set arbitrators
      { principal: addr }
      { active: true, added-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Remove a trusted arbitrator
(define-public (remove-arbitrator (addr principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (map-set arbitrators
      { principal: addr }
      { active: false, added-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Withdraw accumulated fees to contract owner
(define-public (withdraw-treasury (amount uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INVALID-PARAMS)
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (as-contract (stx-transfer? amount tx-sender CONTRACT-OWNER))
  )
)

;; ============================================================
;; FORMAT REGISTRATION
;; ============================================================

;; Register a new podcast format
(define-public (register-format
    (title            (string-ascii 128))
    (description      (string-ascii 512))
    (content-hash     (string-ascii 64))
    (category         (string-ascii 32))
    (segment-types    (string-ascii 256))
    (episode-duration uint)
    (segment-count    uint)
    (transferable     bool)
  )
  (let (
    (format-id (get-next-format-id))
    (caller    tx-sender)
  )
    ;; Validate inputs
    (asserts! (> (len title) u0)            ERR-INVALID-PARAMS)
    (asserts! (> (len content-hash) u0)     ERR-INVALID-PARAMS)
    (asserts! (validate-content-hash content-hash) ERR-INVALID-PARAMS)
    (asserts! (> episode-duration u0)       ERR-INVALID-PARAMS)
    (asserts! (> segment-count u0)          ERR-INVALID-PARAMS)
    (asserts! (<= segment-count u50)        ERR-INVALID-PARAMS)

    ;; Collect registration fee
    (try! (stx-transfer? REGISTRATION-FEE caller (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) REGISTRATION-FEE))

    ;; Store the format record
    (map-set formats
      { format-id: format-id }
      {
        owner:            caller,
        title:            title,
        description:      description,
        content-hash:     content-hash,
        category:         category,
        segment-types:    segment-types,
        episode-duration: episode-duration,
        segment-count:    segment-count,
        registered-at:    stacks-block-height,
        updated-at:       stacks-block-height,
        status:           STATUS-ACTIVE,
        transferable:     transferable,
        version:          u1
      }
    )

    ;; Update owner index
    (append-to-owner-list caller format-id)
    (var-set total-formats (+ (var-get total-formats) u1))

    (ok format-id)
  )
)

;; Register a detailed segment for a format
(define-public (register-segment
    (format-id     uint)
    (segment-index uint)
    (name          (string-ascii 64))
    (description   (string-ascii 256))
    (timing-type   (string-ascii 16))
    (duration-sec  uint)
    (concept-hash  (string-ascii 64))
  )
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner format-entry) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status format-entry) STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0)           ERR-INVALID-PARAMS)
    (asserts! (validate-content-hash concept-hash) ERR-INVALID-PARAMS)
    (asserts! (< segment-index (get segment-count format-entry)) ERR-INVALID-PARAMS)

    (map-set segments
      { format-id: format-id, segment-index: segment-index }
      {
        name:         name,
        description:  description,
        timing-type:  timing-type,
        duration-sec: duration-sec,
        concept-hash: concept-hash
      }
    )
    (ok true)
  )
)

;; Update the off-chain content hash (e.g., after updating the format document)
(define-public (update-content-hash
    (format-id    uint)
    (content-hash (string-ascii 64))
  )
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner format-entry) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status format-entry) STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (validate-content-hash content-hash) ERR-INVALID-PARAMS)

    (map-set formats
      { format-id: format-id }
      (merge format-entry {
        content-hash: content-hash,
        updated-at:   stacks-block-height,
        version:      (+ (get version format-entry) u1)
      })
    )
    (ok true)
  )
)

;; Update format metadata (title, description, category, segment info)
(define-public (update-format-metadata
    (format-id        uint)
    (title            (string-ascii 128))
    (description      (string-ascii 512))
    (category         (string-ascii 32))
    (segment-types    (string-ascii 256))
    (episode-duration uint)
  )
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner format-entry) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status format-entry) STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0)        ERR-INVALID-PARAMS)
    (asserts! (> episode-duration u0)   ERR-INVALID-PARAMS)

    (map-set formats
      { format-id: format-id }
      (merge format-entry {
        title:            title,
        description:      description,
        category:         category,
        segment-types:    segment-types,
        episode-duration: episode-duration,
        updated-at:       stacks-block-height,
        version:          (+ (get version format-entry) u1)
      })
    )
    (ok true)
  )
)

;; Transfer ownership of a format to another principal
(define-public (transfer-format (format-id uint) (new-owner principal))
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner format-entry) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get transferable format-entry)            ERR-TRANSFER-NOT-ALLOWED)
    (asserts! (is-eq (get status format-entry) STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq new-owner tx-sender))          ERR-INVALID-PARAMS)

    (map-set formats
      { format-id: format-id }
      (merge format-entry {
        owner:      new-owner,
        updated-at: stacks-block-height
      })
    )
    (append-to-owner-list new-owner format-id)
    (ok true)
  )
)

;; Suspend a format (owner or arbitrator)
(define-public (suspend-format (format-id uint))
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
    (caller tx-sender)
  )
    (asserts!
      (or (is-eq (get owner format-entry) caller)
          (is-contract-owner)
          (is-arbitrator caller))
      ERR-NOT-AUTHORIZED
    )
    (map-set formats
      { format-id: format-id }
      (merge format-entry {
        status:     STATUS-SUSPENDED,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Reactivate a suspended format (owner only)
(define-public (reactivate-format (format-id uint))
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get owner format-entry) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status format-entry) STATUS-SUSPENDED) ERR-NOT-AUTHORIZED)

    (map-set formats
      { format-id: format-id }
      (merge format-entry {
        status:     STATUS-ACTIVE,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Permanently revoke a format (contract owner / arbitrator only)
(define-public (revoke-format (format-id uint))
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
    (caller tx-sender)
  )
    (asserts!
      (or (is-contract-owner) (is-arbitrator caller))
      ERR-NOT-AUTHORIZED
    )
    (map-set formats
      { format-id: format-id }
      (merge format-entry {
        status:     STATUS-REVOKED,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; ============================================================
;; LICENSING
;; ============================================================

;; Grant a license to a licensee
(define-public (grant-license
    (format-id      uint)
    (licensee       principal)
    (license-type   uint)
    (duration-years uint)
    (fee            uint)
    (scope          (string-ascii 128))
  )
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
    (license-id   (get-next-license-id))
    (expires-at   (if (is-eq duration-years u0)
                    u0
                    (+ stacks-block-height (* duration-years BLOCKS-PER-YEAR))))
    (caller tx-sender)
  )
    (asserts! (is-eq (get owner format-entry) caller) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status format-entry) STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq licensee caller))            ERR-INVALID-PARAMS)
    (asserts! (or (is-eq license-type LICENSE-EXCLUSIVE)
                  (is-eq license-type LICENSE-NON-EXCLUSIVE)
                  (is-eq license-type LICENSE-LIMITED))
              ERR-INVALID-PARAMS)
    (asserts! (> (len scope) u0) ERR-INVALID-PARAMS)

    ;; Fee is collected when the licensee calls accept-license.
    ;; The fee parameter here is informational / to be validated on acceptance.

    (map-set licenses
      { license-id: license-id }
      {
        format-id:    format-id,
        licensor:     caller,
        licensee:     licensee,
        license-type: license-type,
        expires-at:   expires-at,
        granted-at:   stacks-block-height,
        fee-paid:     u0,
        scope:        scope,
        active:       false   ;; becomes active once licensee accepts
      }
    )

    (append-to-format-license-list format-id license-id)
    (var-set total-licenses (+ (var-get total-licenses) u1))

    (ok license-id)
  )
)

;; Licensee accepts the license and pays any required fee
(define-public (accept-license (license-id uint) (fee uint))
  (let (
    (license-entry (unwrap! (map-get? licenses { license-id: license-id }) ERR-LICENSE-NOT-FOUND))
    (caller tx-sender)
  )
    (asserts! (is-eq (get licensee license-entry) caller) ERR-NOT-AUTHORIZED)
    (asserts! (not (get active license-entry))            ERR-ALREADY-LICENSED)

    ;; Collect fee from licensee and forward to licensor
    (if (> fee u0)
      (try! (stx-transfer? fee caller (get licensor license-entry)))
      true
    )

    (map-set licenses
      { license-id: license-id }
      (merge license-entry {
        active:   true,
        fee-paid: fee
      })
    )
    (ok true)
  )
)

;; Revoke a license (licensor only)
(define-public (revoke-license (license-id uint))
  (let (
    (license-entry (unwrap! (map-get? licenses { license-id: license-id }) ERR-LICENSE-NOT-FOUND))
  )
    (asserts! (is-eq (get licensor license-entry) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get active license-entry) ERR-LICENSE-NOT-FOUND)

    (map-set licenses
      { license-id: license-id }
      (merge license-entry { active: false })
    )
    (ok true)
  )
)

;; Check whether a license is currently valid (active and not expired)
(define-read-only (is-license-valid (license-id uint))
  (match (map-get? licenses { license-id: license-id })
    entry
      (and
        (get active entry)
        (or (is-eq (get expires-at entry) u0)
            (< stacks-block-height (get expires-at entry)))
      )
    false
  )
)

;; ============================================================
;; INFRINGEMENT DISPUTES
;; ============================================================

;; File an infringement dispute against a respondent
(define-public (file-dispute
    (format-id     uint)
    (respondent    principal)
    (evidence-hash (string-ascii 64))
    (description   (string-ascii 512))
  )
  (let (
    (format-entry (unwrap! (map-get? formats { format-id: format-id }) ERR-NOT-FOUND))
    (dispute-id   (get-next-dispute-id))
    (caller       tx-sender)
  )
    (asserts! (is-eq (get owner format-entry) caller) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq respondent caller))         ERR-INVALID-PARAMS)
    (asserts! (validate-content-hash evidence-hash)   ERR-INVALID-PARAMS)
    (asserts! (> (len description) u0)                ERR-INVALID-PARAMS)

    ;; Collect dispute filing fee
    (try! (stx-transfer? DISPUTE-FEE caller (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) DISPUTE-FEE))

    (map-set disputes
      { dispute-id: dispute-id }
      {
        format-id:     format-id,
        claimant:      caller,
        respondent:    respondent,
        evidence-hash: evidence-hash,
        description:   description,
        filed-at:      stacks-block-height,
        resolved-at:   u0,
        status:        DISPUTE-OPEN,
        ruling-notes:  ""
      }
    )

    (append-to-format-dispute-list format-id dispute-id)
    (ok dispute-id)
  )
)

;; Respondent submits counter-evidence hash
(define-public (respond-to-dispute
    (dispute-id    uint)
    (evidence-hash (string-ascii 64))
  )
  (let (
    (dispute-entry (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
  )
    (asserts! (is-eq (get respondent dispute-entry) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status dispute-entry) DISPUTE-OPEN)  ERR-DISPUTE-RESOLVED)
    (asserts! (validate-content-hash evidence-hash)            ERR-INVALID-PARAMS)

    ;; Record respondent evidence hash (overwrites claimant's for brevity;
    ;; full audit trail lives in the transaction history on-chain)
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute-entry { evidence-hash: evidence-hash })
    )
    (ok true)
  )
)

;; Resolve a dispute (contract owner or arbitrator)
(define-public (resolve-dispute
    (dispute-id   uint)
    (upheld       bool)
    (ruling-notes (string-ascii 256))
  )
  (let (
    (dispute-entry (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
    (caller tx-sender)
  )
    (asserts!
      (or (is-contract-owner) (is-arbitrator caller))
      ERR-NOT-AUTHORIZED
    )
    (asserts! (is-eq (get status dispute-entry) DISPUTE-OPEN) ERR-DISPUTE-RESOLVED)

    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute-entry {
        status:       (if upheld DISPUTE-UPHELD DISPUTE-DISMISSED),
        resolved-at:  stacks-block-height,
        ruling-notes: ruling-notes
      })
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY QUERIES
;; ============================================================

(define-read-only (get-format (format-id uint))
  (map-get? formats { format-id: format-id })
)

(define-read-only (get-segment (format-id uint) (segment-index uint))
  (map-get? segments { format-id: format-id, segment-index: segment-index })
)

(define-read-only (get-license (license-id uint))
  (map-get? licenses { license-id: license-id })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-owner-formats (owner principal))
  (default-to { format-ids: (list) }
    (map-get? owner-formats { owner: owner }))
)

(define-read-only (get-format-licenses (format-id uint))
  (default-to { license-ids: (list) }
    (map-get? format-licenses { format-id: format-id }))
)

(define-read-only (get-format-disputes (format-id uint))
  (default-to { dispute-ids: (list) }
    (map-get? format-disputes { format-id: format-id }))
)

(define-read-only (get-contract-stats)
  {
    total-formats:    (var-get total-formats),
    total-licenses:   (var-get total-licenses),
    next-format-id:   (var-get next-format-id),
    next-license-id:  (var-get next-license-id),
    next-dispute-id:  (var-get next-dispute-id),
    treasury-balance: (var-get treasury-balance),
    current-block:    stacks-block-height
  }
)

(define-read-only (get-format-status (format-id uint))
  (match (map-get? formats { format-id: format-id })
    entry (ok (get status entry))
    ERR-NOT-FOUND
  )
)

(define-read-only (is-format-owner-check (format-id uint) (addr principal))
  (is-format-owner format-id addr)
)

(define-read-only (get-arbitrator-status (addr principal))
  (default-to { active: false, added-at: u0 }
    (map-get? arbitrators { principal: addr }))
)

(define-read-only (get-registration-fee)
  REGISTRATION-FEE
)

(define-read-only (get-dispute-fee)
  DISPUTE-FEE
)
