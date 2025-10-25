;; title: JuryChain
;; version: 1.0.0
;; summary: Jury assembly protocol with cryptographic verdict transparency
;; description: A decentralized jury system for transparent case verdicts with cryptographic proof

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-already-voted (err u105))
(define-constant err-case-closed (err u106))
(define-constant err-not-juror (err u107))
(define-constant err-insufficient-jurors (err u108))

;; data vars
(define-data-var case-nonce uint u0)
(define-data-var min-jurors uint u3)

;; data maps
(define-map cases
    { case-id: uint }
    {
        plaintiff: principal,
        defendant: principal,
        description: (string-ascii 500),
        status: (string-ascii 20),
        created-at: uint,
        closed-at: (optional uint),
        verdict: (optional bool),
        total-votes: uint,
        guilty-votes: uint,
        not-guilty-votes: uint
    }
)

(define-map jurors
    { case-id: uint, juror: principal }
    {
        registered-at: uint,
        vote-hash: (optional (buff 32)),
        vote: (optional bool),
        revealed: bool
    }
)

(define-map juror-registry
    { juror: principal }
    {
        total-cases: uint,
        active: bool
    }
)

;; private functions
(define-private (is-case-open (case-id uint))
    (match (map-get? cases { case-id: case-id })
        case-data (is-eq (get status case-data) "open")
        false
    )
)

(define-private (is-juror-on-case (case-id uint) (juror principal))
    (is-some (map-get? jurors { case-id: case-id, juror: juror }))
)

;; public functions

;; Create a new case
(define-public (create-case (defendant principal) (description (string-ascii 500)))
    (let
        (
            (new-case-id (+ (var-get case-nonce) u1))
        )
        (asserts! (not (is-eq tx-sender defendant)) err-invalid-status)

        (map-set cases
            { case-id: new-case-id }
            {
                plaintiff: tx-sender,
                defendant: defendant,
                description: description,
                status: "open",
                created-at: stacks-block-height,
                closed-at: none,
                verdict: none,
                total-votes: u0,
                guilty-votes: u0,
                not-guilty-votes: u0
            }
        )

        (var-set case-nonce new-case-id)
        (ok new-case-id)
    )
)

;; Register as a juror for a specific case
(define-public (register-as-juror (case-id uint))
    (let
        (
            (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
        )
        (asserts! (is-eq (get status case-data) "open") err-case-closed)
        (asserts! (not (is-eq tx-sender (get plaintiff case-data))) err-unauthorized)
        (asserts! (not (is-eq tx-sender (get defendant case-data))) err-unauthorized)
        (asserts! (not (is-juror-on-case case-id tx-sender)) err-already-exists)

        (map-set jurors
            { case-id: case-id, juror: tx-sender }
            {
                registered-at: stacks-block-height,
                vote-hash: none,
                vote: none,
                revealed: false
            }
        )

        ;; Update juror registry
        (match (map-get? juror-registry { juror: tx-sender })
            existing-data
                (map-set juror-registry
                    { juror: tx-sender }
                    {
                        total-cases: (+ (get total-cases existing-data) u1),
                        active: true
                    }
                )
            (map-set juror-registry
                { juror: tx-sender }
                {
                    total-cases: u1,
                    active: true
                }
            )
        )

        (ok true)
    )
)

;; Submit encrypted vote (commit phase)
(define-public (commit-vote (case-id uint) (vote-hash (buff 32)))
    (let
        (
            (juror-data (unwrap! (map-get? jurors { case-id: case-id, juror: tx-sender }) err-not-juror))
        )
        (asserts! (is-case-open case-id) err-case-closed)
        (asserts! (is-none (get vote-hash juror-data)) err-already-voted)

        (map-set jurors
            { case-id: case-id, juror: tx-sender }
            (merge juror-data { vote-hash: (some vote-hash) })
        )

        (ok true)
    )
)

;; Reveal vote (reveal phase) - verifies against committed hash
(define-public (reveal-vote (case-id uint) (vote bool) (salt (buff 32)))
    (let
        (
            (juror-data (unwrap! (map-get? jurors { case-id: case-id, juror: tx-sender }) err-not-juror))
            (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
            (computed-hash (sha256 (concat (concat (if vote 0x01 0x00) salt) (unwrap-panic (to-consensus-buff? tx-sender)))))
            (stored-hash (unwrap! (get vote-hash juror-data) err-invalid-status))
        )
        (asserts! (is-case-open case-id) err-case-closed)
        (asserts! (not (get revealed juror-data)) err-already-voted)
        (asserts! (is-eq computed-hash stored-hash) err-unauthorized)

        ;; Update juror vote
        (map-set jurors
            { case-id: case-id, juror: tx-sender }
            (merge juror-data { vote: (some vote), revealed: true })
        )

        ;; Update case vote counts
        (map-set cases
            { case-id: case-id }
            (merge case-data {
                total-votes: (+ (get total-votes case-data) u1),
                guilty-votes: (if vote (+ (get guilty-votes case-data) u1) (get guilty-votes case-data)),
                not-guilty-votes: (if (not vote) (+ (get not-guilty-votes case-data) u1) (get not-guilty-votes case-data))
            })
        )

        (ok true)
    )
)

;; Finalize case and determine verdict
(define-public (finalize-case (case-id uint))
    (let
        (
            (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
        )
        (asserts! (or (is-eq tx-sender (get plaintiff case-data)) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (is-eq (get status case-data) "open") err-invalid-status)
        (asserts! (>= (get total-votes case-data) (var-get min-jurors)) err-insufficient-jurors)

        (let
            (
                (verdict (> (get guilty-votes case-data) (get not-guilty-votes case-data)))
            )
            (map-set cases
                { case-id: case-id }
                (merge case-data {
                    status: "closed",
                    closed-at: (some stacks-block-height),
                    verdict: (some verdict)
                })
            )

            (ok verdict)
        )
    )
)

;; Update minimum jurors required (owner only)
(define-public (set-min-jurors (new-min uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set min-jurors new-min)
        (ok true)
    )
)

;; read only functions

;; Get case details
(define-read-only (get-case (case-id uint))
    (ok (map-get? cases { case-id: case-id }))
)

;; Get juror details for a case
(define-read-only (get-juror-info (case-id uint) (juror principal))
    (ok (map-get? jurors { case-id: case-id, juror: juror }))
)

;; Get juror registry info
(define-read-only (get-juror-registry (juror principal))
    (ok (map-get? juror-registry { juror: juror }))
)

;; Get current case nonce
(define-read-only (get-case-nonce)
    (ok (var-get case-nonce))
)

;; Get minimum jurors required
(define-read-only (get-min-jurors)
    (ok (var-get min-jurors))
)

;; Check if address is juror on case
(define-read-only (is-juror (case-id uint) (juror principal))
    (ok (is-juror-on-case case-id juror))
)

;; Get case status
(define-read-only (get-case-status (case-id uint))
    (ok (match (map-get? cases { case-id: case-id })
        case-data (some (get status case-data))
        none
    ))
)

;; Get case verdict
(define-read-only (get-verdict (case-id uint))
    (ok (match (map-get? cases { case-id: case-id })
        case-data (get verdict case-data)
        none
    ))
)
