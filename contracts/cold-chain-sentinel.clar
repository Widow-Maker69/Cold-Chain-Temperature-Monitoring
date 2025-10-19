;; cold-chain-sentinel.clar
;;
;; This contract monitors and logs temperature data for sensitive shipments, ensuring cold chain integrity.
;; Authorized IoT devices can submit temperature readings, and the contract verifies them against
;; predefined thresholds, creating an immutable audit trail.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and Errors ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u400))
(define-constant ERR-SHIPMENT-NOT-FOUND (err u401))
(define-constant ERR-INVALID-TEMP-RANGE (err u402))
(define-constant ERR-SHIPMENT-NOT-ACTIVE (err u403))
(define-constant ERR-TEMP-OUT-OF-RANGE (err u404))
(define-constant ERR-DEVICE-NOT-AUTHORIZED (err u405))
(define-constant ERR-ALREADY-REGISTERED (err u406))
(define-constant ERR-SHIPMENT-ALREADY-COMPLETED (err u407))
(define-constant ERR-DESCRIPTION-TOO-LONG (err u408))

;;;;;;;;;;;;;;;;;;
;; Data Structures ;;
;;;;;;;;;;;;;;;;;;

;; Represents the status of a monitored shipment
(define-constant STATUS-PENDING u0)
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-COMPLETED u2)

;; Map for shipment details, including temperature thresholds
(define-map shipments uint {
  manager: principal,
  description: (string-utf8 256),
  min-temp: int, ;; Temperature multiplied by 100 (e.g., 2.5C is 250)
  max-temp: int,
  status: uint,
  compliance-breached: bool,
  log-count: uint
})

;; Map to authorize IoT devices to post data for a shipment
(define-map authorized-devices { shipment-id: uint, device-principal: principal } bool)

;; Map for temperature logs
(define-map temp-logs { shipment-id: uint, log-index: uint } {
  timestamp-block: uint,
  recorded-temp: int,
  is-compliant: bool,
  device: principal
})

;;;;;;;;;;;;;;;;;;
;; State Variables ;;
;;;;;;;;;;;;;;;;;;

(define-data-var last-shipment-id uint u0)

;;;;;;;;;;;;;;;;;;;;
;; Public Functions ;;
;;;;;;;;;;;;;;;;;;;;

;; @desc Registers a new shipment to be monitored
;; @param description: A description of the shipment's contents
;; @param min-temp: The minimum allowed temperature (multiplied by 100)
;; @param max-temp: The maximum allowed temperature (multiplied by 100)
;; @returns (response uint uint)
(define-public (register-shipment (description (string-utf8 256)) (min-temp int) (max-temp int))
  (let ((new-id (+ (var-get last-shipment-id) u1)))
    (asserts! (< min-temp max-temp) ERR-INVALID-TEMP-RANGE)
    (asserts! (<= (len description) u256) ERR-DESCRIPTION-TOO-LONG)
    (asserts! (is-none (map-get? shipments new-id)) ERR-ALREADY-REGISTERED)
    (map-set shipments new-id {
      manager: tx-sender,
      description: description,
      min-temp: min-temp,
      max-temp: max-temp,
      status: STATUS-PENDING,
      compliance-breached: false,
      log-count: u0
    })
    (var-set last-shipment-id new-id)
    (print { action: "register-shipment", id: new-id, manager: tx-sender })
    (ok new-id)
  )
)

;; @desc Authorizes or de-authorizes an IoT device for a shipment
;; @param shipment-id: The ID of the shipment
;; @param device-principal: The principal address of the IoT device
;; @param is-authorized: Set to true to authorize, false to revoke
;; @returns (response bool uint)
(define-public (authorize-device (shipment-id uint) (device-principal principal) (is-authorized bool))
  (let ((shipment (unwrap! (map-get? shipments shipment-id) ERR-SHIPMENT-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get manager shipment)) ERR-UNAUTHORIZED)
    (map-set authorized-devices { shipment-id: shipment-id, device-principal: device-principal } is-authorized)
    (print { action: "authorize-device", shipment-id: shipment-id, device: device-principal, status: is-authorized })
    (ok true)
  )
)

;; @desc Activates a shipment, allowing logs to be submitted
;; @param shipment-id: The ID of the shipment to activate
;; @returns (response bool uint)
(define-public (activate-shipment (shipment-id uint))
  (let ((shipment (unwrap! (map-get? shipments shipment-id) ERR-SHIPMENT-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get manager shipment)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status shipment) STATUS-PENDING) ERR-SHIPMENT-NOT-ACTIVE)
    (map-set shipments shipment-id (merge shipment { status: STATUS-ACTIVE }))
    (print { action: "activate-shipment", shipment-id: shipment-id })
    (ok true)
  )
)

;; @desc Submits a temperature reading from an authorized IoT device
;; @param shipment-id: The ID of the shipment
;; @param temperature: The temperature reading (multiplied by 100)
;; @returns (response bool uint)
(define-public (log-temperature (shipment-id uint) (temperature int))
  (let (
    (shipment (unwrap! (map-get? shipments shipment-id) ERR-SHIPMENT-NOT-FOUND))
    (is-auth (default-to false (map-get? authorized-devices { shipment-id: shipment-id, device-principal: tx-sender })))
  )
    (asserts! is-auth ERR-DEVICE-NOT-AUTHORIZED)
    (asserts! (is-eq (get status shipment) STATUS-ACTIVE) ERR-SHIPMENT-NOT-ACTIVE)
    (let (
      (is-compliant (and (>= temperature (get min-temp shipment)) (<= temperature (get max-temp shipment))))
      (new-log-index (+ (get log-count shipment) u1))
    )
      (map-set temp-logs { shipment-id: shipment-id, log-index: new-log-index } {
        timestamp-block: block-height,
        recorded-temp: temperature,
        is-compliant: is-compliant,
        device: tx-sender
      })
      (map-set shipments shipment-id (merge shipment {
        log-count: new-log-index,
        compliance-breached: (or (not is-compliant) (get compliance-breached shipment))
      }))
      (if (not is-compliant)
        (print { warning: "compliance-breach", shipment-id: shipment-id, temp: temperature })
        (print { action: "log-temperature", shipment-id: shipment-id, temp: temperature })
      )
      (ok true)
    )
  )
)

;; @desc Marks a shipment as completed
;; @param shipment-id: The ID of the shipment to complete
;; @returns (response bool uint)
(define-public (complete-shipment (shipment-id uint))
  (let ((shipment (unwrap! (map-get? shipments shipment-id) ERR-SHIPMENT-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get manager shipment)) ERR-UNAUTHORIZED)
    (asserts! (not (is-eq (get status shipment) STATUS-COMPLETED)) ERR-SHIPMENT-ALREADY-COMPLETED)
    (map-set shipments shipment-id (merge shipment { status: STATUS-COMPLETED }))
    (print { action: "complete-shipment", shipment-id: shipment-id })
    (ok true)
  )
)

;;;;;;;;;;;;;;;;;;;
;; Read-Only Functions ;;
;;;;;;;;;;;;;;;;;;;

;; @desc Retrieves details for a specific shipment
;; @param shipment-id: The ID of the shipment
;; @returns (optional {...})
(define-read-only (get-shipment-details (shipment-id uint))
  (map-get? shipments shipment-id)
)

;; @desc Retrieves a specific temperature log
;; @param shipment-id: The ID of the shipment
;; @param log-index: The index of the log entry
;; @returns (optional {...})
(define-read-only (get-temperature-log (shipment-id uint) (log-index uint))
  (map-get? temp-logs { shipment-id: shipment-id, log-index: log-index })
)

;; @desc Checks if a device is authorized for a shipment
;; @param shipment-id: The ID of the shipment
;; @param device-principal: The principal of the device
;; @returns bool
(define-read-only (is-device-authorized (shipment-id uint) (device-principal principal))
  (default-to false (map-get? authorized-devices { shipment-id: shipment-id, device-principal: device-principal }))
)

;; @desc Returns the total number of shipments registered
;; @returns uint
(define-read-only (get-total-shipments)
  (var-get last-shipment-id)
)