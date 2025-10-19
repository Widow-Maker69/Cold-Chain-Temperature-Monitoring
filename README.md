# Cold Chain Sentinel Smart Contract

A Clarity smart contract for monitoring and logging temperature data for sensitive shipments, ensuring cold chain integrity through blockchain-based immutable audit trails.

## Overview

The Cold Chain Sentinel contract enables real-time temperature monitoring of shipments that require strict temperature control (pharmaceuticals, vaccines, perishable foods, etc.). Authorized IoT devices can submit temperature readings, which are verified against predefined thresholds and stored immutably on the blockchain.

## Features

- **Shipment Registration**: Register new shipments with custom temperature thresholds
- **Device Authorization**: Manage IoT device permissions for temperature logging
- **Real-time Monitoring**: Log temperature readings from authorized devices
- **Compliance Tracking**: Automatic detection and flagging of temperature violations
- **Immutable Audit Trail**: All temperature logs stored permanently on-chain
- **Shipment Lifecycle Management**: Track shipment status from pending to completion

## Technical Specifications

- **Language**: Clarity
- **Clarinet Version**: 0.31.1
- **Temperature Format**: Multiplied by 100 (e.g., 2.5°C = 250, -18.5°C = -1850)

## Contract Architecture

### Constants

- **Status Codes**:
  - `STATUS-PENDING (u0)`: Shipment registered but not yet active
  - `STATUS-ACTIVE (u1)`: Shipment active and accepting temperature logs
  - `STATUS-COMPLETED (u2)`: Shipment completed

- **Error Codes**:
  - `ERR-UNAUTHORIZED (u400)`: Caller not authorized for this action
  - `ERR-SHIPMENT-NOT-FOUND (u401)`: Shipment ID does not exist
  - `ERR-INVALID-TEMP-RANGE (u402)`: Invalid temperature range (min >= max)
  - `ERR-SHIPMENT-NOT-ACTIVE (u403)`: Shipment not in active status
  - `ERR-DEVICE-NOT-AUTHORIZED (u405)`: Device not authorized for this shipment
  - `ERR-ALREADY-REGISTERED (u406)`: Shipment ID already exists
  - `ERR-SHIPMENT-ALREADY-COMPLETED (u407)`: Shipment already marked as completed
  - `ERR-DESCRIPTION-TOO-LONG (u408)`: Description exceeds 256 characters

### Data Structures

#### Shipments Map
```clarity
{
  manager: principal,              // Shipment manager address
  description: (string-utf8 256),  // Shipment description
  min-temp: int,                   // Minimum temperature threshold
  max-temp: int,                   // Maximum temperature threshold
  status: uint,                    // Current status
  compliance-breached: bool,       // Has any violation occurred
  log-count: uint                  // Number of temperature logs
}
```

#### Temperature Logs Map
```clarity
{
  timestamp-block: uint,    // Block height when logged
  recorded-temp: int,       // Temperature reading
  is-compliant: bool,       // Within acceptable range
  device: principal         // Device that logged the reading
}
```

#### Authorized Devices Map
```clarity
{ shipment-id: uint, device-principal: principal } -> bool
```

## Public Functions

### `register-shipment`

Registers a new shipment for temperature monitoring.

**Parameters**:
- `description` (string-utf8 256): Description of shipment contents
- `min-temp` (int): Minimum allowed temperature (×100)
- `max-temp` (int): Maximum allowed temperature (×100)

**Returns**: `(response uint uint)` - Shipment ID on success

**Example**:
```clarity
(contract-call? .cold-chain-sentinel register-shipment 
  u"Pfizer COVID-19 Vaccines - Batch XYZ123" 
  -8000  ;; -80°C
  -6000) ;; -60°C
```

### `authorize-device`

Authorizes or revokes authorization for an IoT device to log temperatures.

**Parameters**:
- `shipment-id` (uint): ID of the shipment
- `device-principal` (principal): Device's blockchain address
- `is-authorized` (bool): true to authorize, false to revoke

**Returns**: `(response bool uint)`

**Access**: Only shipment manager

**Example**:
```clarity
(contract-call? .cold-chain-sentinel authorize-device 
  u1 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  true)
```

### `activate-shipment`

Activates a shipment, allowing temperature logs to be submitted.

**Parameters**:
- `shipment-id` (uint): ID of the shipment to activate

**Returns**: `(response bool uint)`

**Access**: Only shipment manager

**Example**:
```clarity
(contract-call? .cold-chain-sentinel activate-shipment u1)
```

### `log-temperature`

Submits a temperature reading from an authorized device.

**Parameters**:
- `shipment-id` (uint): ID of the shipment
- `temperature` (int): Temperature reading (×100)

**Returns**: `(response bool uint)`

**Access**: Only authorized devices for the shipment

**Example**:
```clarity
(contract-call? .cold-chain-sentinel log-temperature u1 -7500) ;; -75°C
```

### `complete-shipment`

Marks a shipment as completed, preventing further temperature logs.

**Parameters**:
- `shipment-id` (uint): ID of the shipment to complete

**Returns**: `(response bool uint)`

**Access**: Only shipment manager

**Example**:
```clarity
(contract-call? .cold-chain-sentinel complete-shipment u1)
```

## Read-Only Functions

### `get-shipment-details`

Retrieves complete details for a shipment.

**Parameters**:
- `shipment-id` (uint): ID of the shipment

**Returns**: `(optional {...})` - Shipment details or none

**Example**:
```clarity
(contract-call? .cold-chain-sentinel get-shipment-details u1)
```

### `get-temperature-log`

Retrieves a specific temperature log entry.

**Parameters**:
- `shipment-id` (uint): ID of the shipment
- `log-index` (uint): Index of the log entry (1-based)

**Returns**: `(optional {...})` - Log entry or none

**Example**:
```clarity
(contract-call? .cold-chain-sentinel get-temperature-log u1 u5)
```

### `is-device-authorized`

Checks if a device is authorized for a shipment.

**Parameters**:
- `shipment-id` (uint): ID of the shipment
- `device-principal` (principal): Device address to check

**Returns**: `bool` - Authorization status

**Example**:
```clarity
(contract-call? .cold-chain-sentinel is-device-authorized 
  u1 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### `get-total-shipments`

Returns the total number of registered shipments.

**Returns**: `uint` - Total shipment count

**Example**:
```clarity
(contract-call? .cold-chain-sentinel get-total-shipments)
```

## Usage Workflow

### Standard Workflow

1. **Register Shipment**
   ```clarity
   (register-shipment "Medical Supplies" 200 800) ;; 2°C to 8°C
   ```

2. **Authorize IoT Devices**
   ```clarity
   (authorize-device u1 'ST1... true)
   (authorize-device u1 'ST2... true)
   ```

3. **Activate Shipment**
   ```clarity
   (activate-shipment u1)
   ```

4. **Log Temperatures** (from authorized devices)
   ```clarity
   (log-temperature u1 550) ;; 5.5°C - compliant
   (log-temperature u1 950) ;; 9.5°C - breach!
   ```

5. **Complete Shipment**
   ```clarity
   (complete-shipment u1)
   ```

### Event Logging

The contract emits events for all significant actions:

- `register-shipment`: When a new shipment is registered
- `authorize-device`: When device authorization changes
- `activate-shipment`: When a shipment becomes active
- `log-temperature`: When a compliant temperature is logged
- `compliance-breach`: When temperature exceeds thresholds
- `complete-shipment`: When a shipment is completed

## Security Considerations

- **Access Control**: Only shipment managers can authorize devices and modify shipment status
- **Device Authentication**: Only authorized devices can log temperatures
- **Immutable Records**: Temperature logs cannot be modified or deleted
- **Status Protection**: Completed shipments cannot accept new logs
- **Input Validation**: All inputs are validated before processing

## Use Cases

- **Pharmaceutical Distribution**: Monitor vaccine and medication transport
- **Food Supply Chain**: Track perishable goods during shipping
- **Medical Samples**: Ensure proper handling of biological specimens
- **Chemical Transport**: Verify temperature-sensitive materials remain safe
- **Regulatory Compliance**: Provide tamper-proof audit trails for inspections

## Testing

Run contract checks:
```bash
clarinet check
```

Run test suite:
```bash
clarinet test
```

## Development

### Prerequisites

- Clarinet 0.31.1 or compatible version
- Stacks blockchain development environment

### Installation

1. Clone the repository
2. Place the contract in `contracts/cold-chain-sentinel.clar`
3. Run `clarinet check` to verify

### Contributing

Contributions are welcome! Please ensure:
- Code passes `clarinet check` without errors
- Functions include proper documentation
- Test coverage for new features

## License

[Specify your license here]

## Support

For issues, questions, or contributions, please [specify contact method or repository link].

---

**Version**: 1.0.0  
**Last Updated**: October 2025