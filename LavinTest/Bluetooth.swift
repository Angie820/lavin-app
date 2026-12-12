import CoreBluetooth
import Foundation

enum LavinBLE {
    /// Egen tjänst-UUID som både sändare och mottagare känner till.
    static let serviceUUID = CBUUID(string: "6A1B7E2C-4F3D-4C8A-9B0E-5D2F1A7C3E91")
}

/// Sänder en Bluetooth-fyr (BLE-annons) med lavinappens tjänst-UUID.
/// Fortsätter i bakgrunden tack vare bakgrundsläget "bluetooth-peripheral".
final class BeaconAdvertiser: NSObject, CBPeripheralManagerDelegate {
    private var manager: CBPeripheralManager?
    private var wantsRunning = false
    private var serviceAdded = false

    func start() {
        wantsRunning = true
        if manager == nil {
            manager = CBPeripheralManager(delegate: self, queue: nil,
                                          options: [CBPeripheralManagerOptionShowPowerAlertKey: true])
        } else {
            advertiseIfPossible()
        }
    }

    func stop() {
        wantsRunning = false
        manager?.stopAdvertising()
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        if peripheral.state == .poweredOn {
            if !serviceAdded {
                peripheral.add(CBMutableService(type: LavinBLE.serviceUUID, primary: true))
                serviceAdded = true
            }
            advertiseIfPossible()
        }
    }

    private func advertiseIfPossible() {
        guard wantsRunning, let m = manager, m.state == .poweredOn, !m.isAdvertising else { return }
        m.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [LavinBLE.serviceUUID],
            CBAdvertisementDataLocalNameKey: "Lavin",
        ])
    }
}

/// Letar efter fyrar och rapporterar signalstyrkan (RSSI, dBm) från den starkaste.
final class BeaconScanner: NSObject, CBCentralManagerDelegate {
    /// Anropas på huvudtråden med (enhets-id, RSSI).
    var onRSSI: ((UUID, Int) -> Void)?
    private(set) var isPoweredOn = false
    private var manager: CBCentralManager?
    private var wantsRunning = false

    func start() {
        wantsRunning = true
        if manager == nil {
            manager = CBCentralManager(delegate: self, queue: nil)
        } else {
            scanIfPossible()
        }
    }

    func stop() {
        wantsRunning = false
        manager?.stopScan()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        isPoweredOn = central.state == .poweredOn
        scanIfPossible()
    }

    private func scanIfPossible() {
        guard wantsRunning, let m = manager, m.state == .poweredOn else { return }
        m.scanForPeripherals(withServices: [LavinBLE.serviceUUID],
                             options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let value = RSSI.intValue
        guard value < 0, value > -120 else { return } // 127 = okänt värde
        onRSSI?(peripheral.identifier, value)
    }
}
