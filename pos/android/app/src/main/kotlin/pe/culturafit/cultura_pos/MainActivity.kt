package pe.culturafit.cultura_pos

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val canal = "culturafit/escpos_bt"
    private val sppUuid = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result ->
            when (call.method) {
                "listarDispositivos" -> listarDispositivos(result)
                "imprimirBytes" -> {
                    val mac = call.argument<String>("mac")
                    val bytes = call.argument<ByteArray>("bytes")
                    if (mac.isNullOrBlank() || bytes == null) {
                        result.error("ARGUMENTO", "Se requiere dirección MAC y bytes ESC/POS", null)
                    } else {
                        imprimirBytes(mac, bytes, result)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun adapter(): BluetoothAdapter? {
        val mgr = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return mgr?.adapter
    }

    private fun tienePermisoBt(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun pedirPermisoBt() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN),
                1041,
            )
        }
    }

    private fun listarDispositivos(result: MethodChannel.Result) {
        if (!tienePermisoBt()) {
            pedirPermisoBt()
            result.error("PERMISO_BT", "Concede permiso Bluetooth e intenta nuevamente", null)
            return
        }
        val adp = adapter()
        if (adp == null || !adp.isEnabled) {
            result.error("BT_INACTIVO", "Activa el Bluetooth en el dispositivo", null)
            return
        }
        val lista = adp.bondedDevices.map { d ->
            mapOf("nombre" to (d.name ?: "Impresora"), "mac" to d.address)
        }
        result.success(lista)
    }

    private fun imprimirBytes(mac: String, bytes: ByteArray, result: MethodChannel.Result) {
        if (!tienePermisoBt()) {
            pedirPermisoBt()
            result.error("PERMISO_BT", "Concede permiso Bluetooth e intenta nuevamente", null)
            return
        }
        val adp = adapter()
        if (adp == null || !adp.isEnabled) {
            result.error("BT_INACTIVO", "Bluetooth no disponible o apagado", null)
            return
        }
        val main = Handler(Looper.getMainLooper())
        thread(start = true) {
            try {
                val dev = adp.getRemoteDevice(mac.trim())
                adp.cancelDiscovery()
                val sock = dev.createRfcommSocketToServiceRecord(sppUuid)
                sock.use {
                    it.connect()
                    it.outputStream.write(bytes)
                    it.outputStream.flush()
                }
                main.post { result.success(true) }
            } catch (e: Exception) {
                main.post { result.error("BT_PRINT", e.message ?: "Error imprimiendo por Bluetooth", null) }
            }
        }
    }
}
