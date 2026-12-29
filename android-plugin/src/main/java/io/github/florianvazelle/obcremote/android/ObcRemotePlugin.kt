package io.github.florianvazelle.obcremote.android

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.ParcelUuid
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.util.ArrayDeque
import java.util.UUID
import java.util.concurrent.LinkedBlockingQueue

/**
 * An OpenBikeControl Bluetooth LE peripheral and mDNS announcement, exposed to Godot as the `ObcRemote` singleton.
 *
 * Android calls back on its own threads, so events are queued and drained by [poll] as `type|id|text` strings;
 * nothing calls into Godot from another thread. All state is guarded by this object's lock.
 */
// startBluetooth checks the permissions before anything else runs, and Android ends the app when they are taken back.
@SuppressLint("MissingPermission", "InlinedApi")
class ObcRemotePlugin(godot: Godot) : GodotPlugin(godot) {

    /** A device that has used our service. Android allows one notification in flight per device. */
    private class Client(val device: BluetoothDevice) {
        var subscribed = false
        var sending = false
        val queue = ArrayDeque<ByteArray>()
    }

    private val events = LinkedBlockingQueue<String>()
    private val clients = HashMap<String, Client>()
    private var info = mapOf<UUID, ByteArray>()
    private var state = byteArrayOf(BUTTON_STATE_MESSAGE)
    private var server: BluetoothGattServer? = null
    private var advertising: AdvertiseCallback? = null
    private var registration: NsdManager.RegistrationListener? = null
    private var watchingAdapter = false

    override fun getPluginName() = "ObcRemote"

    private val manager get() = activity?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager

    /** Events since the last call, each as "type|id|text". */
    @UsedByGodot
    fun poll(): Array<String> {
        val out = ArrayList<String>()
        events.drainTo(out)
        return out.toTypedArray()
    }

    // Network

    @UsedByGodot
    @Synchronized
    fun startNetwork(port: Int, id: String) {
        if (registration != null) return
        val nsd = activity?.getSystemService(Context.NSD_SERVICE) as? NsdManager
            ?: return emit("network", "failed", "this phone cannot announce itself on the network.")
        val service = NsdServiceInfo().apply {
            serviceName = NAME
            serviceType = "_openbikecontrol._tcp"
            this.port = port
            setAttribute("version", "1")
            setAttribute("id", id)
            setAttribute("name", NAME)
            setAttribute("service-uuids", SERVICE.toString())
            setAttribute("manufacturer", MANUFACTURER)
            setAttribute("model", MODEL)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(registered: NsdServiceInfo) = emit("network", "ready", "")
            override fun onRegistrationFailed(failed: NsdServiceInfo, error: Int) = synchronized(this@ObcRemotePlugin) {
                registration = null
                emit("network", "failed", "could not be announced (code $error).")
            }
            override fun onServiceUnregistered(gone: NsdServiceInfo) {}
            override fun onUnregistrationFailed(kept: NsdServiceInfo, error: Int) {}
        }
        registration = listener
        nsd.registerService(service, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    // Bluetooth

    /** (Re)starts the peripheral; the result comes as a "bluetooth" event. */
    @UsedByGodot
    @Synchronized
    fun startBluetooth(id: String) {
        stopBluetooth()
        val context = activity ?: return
        val adapter = manager?.adapter ?: return failBluetooth("this phone has no Bluetooth.")
        if (Build.VERSION.SDK_INT >= 31 && PERMISSIONS.any { context.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED })
            return failBluetooth("allow “Nearby devices” for $NAME in the system settings.")
        if (!watchingAdapter) {
            context.applicationContext.registerReceiver(adapterWatcher, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED))
            watchingAdapter = true
        }
        if (!adapter.isEnabled) return failBluetooth(TURNED_OFF)
        if (adapter.bluetoothLeAdvertiser == null) return failBluetooth("this phone cannot act as a Bluetooth controller.")

        val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: "0"
        info = mapOf(
            short(0x2A29) to MANUFACTURER, short(0x2A24) to MODEL, short(0x2A25) to id,
            short(0x2A27) to "1", short(0x2A26) to version, short(0x2A28) to version,
        ).mapValues { it.value.toByteArray() }
        server = manager?.openGattServer(context.applicationContext, serverCallback)
            ?: return failBluetooth("did not start.")
        // One service at a time: onServiceAdded adds the next.
        val deviceInfo = BluetoothGattService(DEVICE_INFO, BluetoothGattService.SERVICE_TYPE_PRIMARY)
        for (uuid in info.keys) deviceInfo.addCharacteristic(BluetoothGattCharacteristic(uuid,
            BluetoothGattCharacteristic.PROPERTY_READ, BluetoothGattCharacteristic.PERMISSION_READ))
        if (server?.addService(deviceInfo) != true) failBluetooth("did not start.")
    }

    /** Sends a button change to every subscribed app; [held] is what reading the state returns from now on. */
    @UsedByGodot
    @Synchronized
    fun send(change: ByteArray, held: ByteArray) {
        state = held
        for (client in clients.values) if (client.subscribed) {
            client.queue.add(change)
            if (!client.sending) sendNext(client)
        }
    }

    private fun sendNext(client: Client) {
        client.sending = false
        val server = server ?: return
        val characteristic = server.getService(SERVICE)?.getCharacteristic(BUTTON_STATE) ?: return
        while (!client.sending) {
            val message = client.queue.poll() ?: return
            // When it does not start no callback comes, so the loop goes on with the next one.
            client.sending = if (Build.VERSION.SDK_INT >= 33) {
                server.notifyCharacteristicChanged(client.device, characteristic, false, message) == BluetoothStatusCodes.SUCCESS
            } else {
                @Suppress("DEPRECATION")
                characteristic.value = message
                @Suppress("DEPRECATION")
                server.notifyCharacteristicChanged(client.device, characteristic, false)
            }
        }
    }

    private fun addControllerService() {
        val service = BluetoothGattService(SERVICE, BluetoothGattService.SERVICE_TYPE_PRIMARY)
        val buttons = BluetoothGattCharacteristic(BUTTON_STATE,
            BluetoothGattCharacteristic.PROPERTY_READ or BluetoothGattCharacteristic.PROPERTY_NOTIFY,
            BluetoothGattCharacteristic.PERMISSION_READ)
        buttons.addDescriptor(BluetoothGattDescriptor(SUBSCRIPTION,
            BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE))
        service.addCharacteristic(buttons)
        for (uuid in listOf(HAPTIC, APP_INFO)) service.addCharacteristic(BluetoothGattCharacteristic(uuid,
            BluetoothGattCharacteristic.PROPERTY_WRITE or BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE,
            BluetoothGattCharacteristic.PERMISSION_WRITE))
        if (server?.addService(service) != true) failBluetooth("did not start.")
    }

    /** The service id fills the advertisement, so the phone's name goes in the scan response, if it fits. */
    private fun advertise(withName: Boolean) {
        val adapter = manager?.adapter ?: return
        val callback = object : AdvertiseCallback() {
            override fun onStartSuccess(settings: AdvertiseSettings) = synchronized(this@ObcRemotePlugin) {
                if (advertising === this) emit("bluetooth", "ready", adapter.name ?: NAME)
            }

            override fun onStartFailure(error: Int) = synchronized(this@ObcRemotePlugin) {
                if (advertising !== this) return@synchronized
                if (error == ADVERTISE_FAILED_DATA_TOO_LARGE && withName) advertise(false)
                else failBluetooth("could not be announced (code $error).")
            }
        }
        advertising = callback
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(true)
            .build()
        adapter.bluetoothLeAdvertiser?.startAdvertising(settings,
            AdvertiseData.Builder().addServiceUuid(ParcelUuid(SERVICE)).build(),
            AdvertiseData.Builder().setIncludeDeviceName(withName).build(), callback)
            ?: failBluetooth(TURNED_OFF)
    }

    private fun failBluetooth(reason: String) {
        stopBluetooth()
        emit("bluetooth", "failed", reason)
    }

    private fun stopBluetooth() {
        advertising?.let { manager?.adapter?.bluetoothLeAdvertiser?.stopAdvertising(it) }
        advertising = null
        server?.close()
        server = null
        for (id in clients.keys) emit("disconnected", id, "")
        clients.clear()
    }

    private val adapterWatcher = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = synchronized(this@ObcRemotePlugin) {
            if (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, 0) == BluetoothAdapter.STATE_TURNING_OFF) failBluetooth(TURNED_OFF)
        }
    }

    /**
     * Android also reports connections that are not for us, such as the rider's watch,
     * so a device only counts as an app once it subscribes or writes.
     */
    private fun clientFor(device: BluetoothDevice) = clients.getOrPut(device.address) {
        emit("connected", device.address, "")
        Client(device)
    }

    private val serverCallback = object : BluetoothGattServerCallback() {
        override fun onServiceAdded(status: Int, service: BluetoothGattService) = synchronized(this@ObcRemotePlugin) {
            if (server == null) return@synchronized
            if (status != BluetoothGatt.GATT_SUCCESS) failBluetooth("did not start (code $status).")
            else if (service.uuid == DEVICE_INFO) addControllerService()
            else advertise(true)
        }

        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) = synchronized(this@ObcRemotePlugin) {
            if (newState == BluetoothProfile.STATE_DISCONNECTED && clients.remove(device.address) != null)
                emit("disconnected", device.address, "")
        }

        override fun onNotificationSent(device: BluetoothDevice, status: Int) = synchronized(this@ObcRemotePlugin) {
            clients[device.address]?.let { sendNext(it) } ?: Unit
        }

        override fun onCharacteristicReadRequest(device: BluetoothDevice, requestId: Int, offset: Int,
                characteristic: BluetoothGattCharacteristic) = synchronized(this@ObcRemotePlugin) {
            answer(device, requestId, offset, if (characteristic.uuid == BUTTON_STATE) state else info[characteristic.uuid])
        }

        override fun onDescriptorReadRequest(device: BluetoothDevice, requestId: Int, offset: Int,
                descriptor: BluetoothGattDescriptor) = synchronized(this@ObcRemotePlugin) {
            val subscribed = clients[device.address]?.subscribed == true
            answer(device, requestId, offset, byteArrayOf(if (subscribed) 1 else 0, 0))
        }

        // Prepared pieces arrive in order too, so they go to the same stream as plain writes.
        override fun onCharacteristicWriteRequest(device: BluetoothDevice, requestId: Int, characteristic: BluetoothGattCharacteristic,
                preparedWrite: Boolean, responseNeeded: Boolean, offset: Int, value: ByteArray?) = synchronized(this@ObcRemotePlugin) {
            val bytes = value ?: ByteArray(0)
            clientFor(device)
            // Nothing drains the events while the app is in the background.
            if (events.size < MAX_EVENTS) emit("data", device.address, bytes.joinToString("") { "%02x".format(it) })
            if (responseNeeded) server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, bytes)
        }

        override fun onExecuteWrite(device: BluetoothDevice, requestId: Int, execute: Boolean) = synchronized(this@ObcRemotePlugin) {
            server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            Unit
        }

        override fun onDescriptorWriteRequest(device: BluetoothDevice, requestId: Int, descriptor: BluetoothGattDescriptor,
                preparedWrite: Boolean, responseNeeded: Boolean, offset: Int, value: ByteArray?) = synchronized(this@ObcRemotePlugin) {
            clientFor(device).subscribed = value?.firstOrNull()?.toInt() == 1
            if (responseNeeded) server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value)
        }

        private fun answer(device: BluetoothDevice, requestId: Int, offset: Int, value: ByteArray?) {
            if (value == null || offset > value.size)
                server?.sendResponse(device, requestId, BluetoothGatt.GATT_INVALID_OFFSET, offset, null)
            else
                server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value.copyOfRange(offset, value.size))
        }
    }

    @Synchronized
    override fun onMainDestroy() {
        stopBluetooth()
        if (watchingAdapter) activity?.applicationContext?.unregisterReceiver(adapterWatcher)
        watchingAdapter = false
        registration?.let { (activity?.getSystemService(Context.NSD_SERVICE) as? NsdManager)?.unregisterService(it) }
        registration = null
    }

    private fun emit(type: String, id: String, text: String) {
        events.add("$type|$id|$text")
    }

    private companion object {
        const val NAME = "OBC Remote"
        const val MANUFACTURER = "OBC Remote"
        const val MODEL = "Android app"
        const val TURNED_OFF = "turned off."
        const val MAX_EVENTS = 1000
        const val BUTTON_STATE_MESSAGE: Byte = 1
        val PERMISSIONS = listOf(Manifest.permission.BLUETOOTH_ADVERTISE, Manifest.permission.BLUETOOTH_CONNECT)
        val SERVICE: UUID = UUID.fromString("d273f680-d548-419d-b9d1-fa0472345229")
        val BUTTON_STATE: UUID = UUID.fromString("d273f681-d548-419d-b9d1-fa0472345229")
        val HAPTIC: UUID = UUID.fromString("d273f682-d548-419d-b9d1-fa0472345229")
        val APP_INFO: UUID = UUID.fromString("d273f683-d548-419d-b9d1-fa0472345229")
        val DEVICE_INFO: UUID = short(0x180A)
        val SUBSCRIPTION: UUID = short(0x2902)

        fun short(id: Int): UUID = UUID.fromString("0000%04x-0000-1000-8000-00805f9b34fb".format(id))
    }
}
