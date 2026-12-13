package pe.culturafit.cultura_pos

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/**
 * Puente de impresión ESC/POS por Bluetooth clásico (SPP).
 *
 * - Si falta el permiso BLUETOOTH_CONNECT se pide y la operación se reanuda
 *   sola al concederlo (no hace falta volver a tocar «Imprimir»).
 * - La conexión tiene tiempo límite (las impresoras apagadas dejaban connect()
 *   colgado) y se reintenta con tres métodos: seguro, inseguro y canal 1.
 * - El ticket se envía por partes con pausas cortas para no desbordar el búfer
 *   de las impresoras térmicas económicas.
 */
class MainActivity : FlutterActivity() {
    private val canal = "culturafit/escpos_bt"
    private val sppUuid = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val codigoPermiso = 1041
    private val main = Handler(Looper.getMainLooper())

    // Operación que espera la respuesta del permiso (solo una a la vez)
    private var pendiente: ((Boolean) -> Unit)? = null

    companion object {
        private const val TIEMPO_CONEXION_MS = 8000L
        private const val INTENTOS = 3
        private const val TAM_BLOQUE = 256
        private const val PAUSA_BLOQUE_MS = 15L
        private const val PAUSA_CIERRE_MS = 400L
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result ->
            val unaVez = RespuestaUnica(result)
            when (call.method) {
                "listarDispositivos" -> conPermiso(unaVez) { listarDispositivos(unaVez) }
                "imprimirBytes" -> {
                    val mac = call.argument<String>("mac")
                    val bytes = call.argument<ByteArray>("bytes")
                    if (mac.isNullOrBlank() || bytes == null) {
                        unaVez.error("ARGUMENTO", "Se requiere dirección MAC y bytes ESC/POS")
                    } else {
                        conPermiso(unaVez) { imprimirBytes(mac.trim(), bytes, unaVez) }
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "culturafit/compartir").setMethodCallHandler { call, result ->
            when (call.method) {
                "whatsappPdf" -> result.success(
                    whatsappPdf(call.argument<String>("ruta"), call.argument<String>("telefono"), call.argument<String>("texto")),
                )
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Abre el chat del cliente en WhatsApp (o WhatsApp Business) con el PDF del
     * ticket adjunto: el cajero solo toca Enviar. El extra "jid" elige el chat;
     * si WhatsApp lo ignora, muestra su lista de contactos.
     */
    private fun whatsappPdf(ruta: String?, telefono: String?, texto: String?): Boolean {
        if (ruta.isNullOrBlank() || telefono.isNullOrBlank()) return false
        val archivo = File(ruta)
        if (!archivo.exists()) return false
        val uri = FileProvider.getUriForFile(this, "$packageName.compartir", archivo)
        for (paquete in listOf("com.whatsapp", "com.whatsapp.w4b")) {
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "application/pdf"
                setPackage(paquete)
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!texto.isNullOrBlank()) putExtra(Intent.EXTRA_TEXT, texto)
                putExtra("jid", "$telefono@s.whatsapp.net")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
            }
        }
        return false
    }

    /** Evita responder dos veces al mismo llamado (Flutter lo considera un error fatal). */
    private inner class RespuestaUnica(private val r: MethodChannel.Result) {
        private val usada = AtomicBoolean(false)
        fun ok(v: Any?) { if (usada.compareAndSet(false, true)) main.post { r.success(v) } }
        fun error(codigo: String, mensaje: String) { if (usada.compareAndSet(false, true)) main.post { r.error(codigo, mensaje, null) } }
    }

    private fun adapter(): BluetoothAdapter? = (getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    private fun permisosNecesarios(): Array<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN)
        } else emptyArray()

    private fun tienePermisoBt(): Boolean = permisosNecesarios().all {
        ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
    }

    /** Ejecuta [accion] con permiso; si falta, lo pide y la reanuda al concederse. */
    private fun conPermiso(r: RespuestaUnica, accion: () -> Unit) {
        if (tienePermisoBt()) return accion()
        if (pendiente != null) {
            r.error("PERMISO_BT", "Ya se está pidiendo el permiso Bluetooth: respóndelo e intenta de nuevo")
            return
        }
        pendiente = { concedido ->
            if (concedido) accion() else r.error("PERMISO_DENEGADO", "Sin permiso Bluetooth no se puede imprimir. Concédelo en Ajustes → Apps → POS → Permisos.")
        }
        ActivityCompat.requestPermissions(this, permisosNecesarios(), codigoPermiso)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != codigoPermiso) return
        val continuar = pendiente
        pendiente = null
        continuar?.invoke(grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED })
    }

    private fun listarDispositivos(r: RespuestaUnica) {
        val adp = adapter()
        if (adp == null || !adp.isEnabled) {
            r.error("BT_INACTIVO", "Activa el Bluetooth en el dispositivo")
            return
        }
        try {
            r.ok(adp.bondedDevices.map { d -> mapOf("nombre" to (d.name ?: "Impresora"), "mac" to d.address) })
        } catch (e: SecurityException) {
            r.error("PERMISO_BT", "Concede permiso Bluetooth e intenta nuevamente")
        }
    }

    private fun imprimirBytes(mac: String, bytes: ByteArray, r: RespuestaUnica) {
        val adp = adapter()
        if (adp == null || !adp.isEnabled) {
            r.error("BT_INACTIVO", "Bluetooth no disponible o apagado")
            return
        }
        thread(start = true, name = "escpos-bt") {
            var ultimo: Exception? = null
            for (intento in 1..INTENTOS) {
                try {
                    val dev = adp.getRemoteDevice(mac)
                    try { adp.cancelDiscovery() } catch (_: SecurityException) {}
                    conectar(dev).use { sock -> enviarPorPartes(sock, bytes) }
                    r.ok(true)
                    return@thread
                } catch (e: SecurityException) {
                    r.error("PERMISO_BT", "Concede permiso Bluetooth e intenta nuevamente")
                    return@thread
                } catch (e: Exception) {
                    ultimo = e
                    Thread.sleep(500L * intento)
                }
            }
            r.error(
                "BT_PRINT",
                "No se pudo conectar con la impresora tras $INTENTOS intentos. Verifica que esté encendida, con papel y cerca. " +
                    "(${ultimo?.message ?: "sin detalle"})",
            )
        }
    }

    /** Conecta con tiempo límite probando socket seguro, inseguro y canal 1. */
    private fun conectar(dev: BluetoothDevice): BluetoothSocket {
        val fabricas: List<() -> BluetoothSocket> = listOf(
            { dev.createRfcommSocketToServiceRecord(sppUuid) },
            { dev.createInsecureRfcommSocketToServiceRecord(sppUuid) },
            { dev.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType).invoke(dev, 1) as BluetoothSocket },
        )
        var ultimo: Exception? = null
        for (crear in fabricas) {
            val sock = try { crear() } catch (e: Exception) { ultimo = e; continue }
            // connect() no tiene tiempo límite propio: un vigilante cierra el socket si se pasa
            val vencido = AtomicBoolean(false)
            val vigilante = thread(start = true, name = "escpos-bt-timeout") {
                try {
                    Thread.sleep(TIEMPO_CONEXION_MS)
                    vencido.set(true)
                    sock.close()
                } catch (_: InterruptedException) {
                } catch (_: IOException) {
                }
            }
            try {
                sock.connect()
                vigilante.interrupt()
                return sock
            } catch (e: Exception) {
                vigilante.interrupt()
                try { sock.close() } catch (_: IOException) {}
                ultimo = if (vencido.get()) IOException("la impresora no respondió en ${TIEMPO_CONEXION_MS / 1000} s") else e
            }
        }
        throw ultimo ?: IOException("no se pudo abrir el socket Bluetooth")
    }

    private fun enviarPorPartes(sock: BluetoothSocket, bytes: ByteArray) {
        val out = sock.outputStream
        var i = 0
        while (i < bytes.size) {
            val fin = minOf(i + TAM_BLOQUE, bytes.size)
            out.write(bytes, i, fin - i)
            out.flush()
            i = fin
            if (i < bytes.size) Thread.sleep(PAUSA_BLOQUE_MS)
        }
        // Algunas impresoras descartan lo último si el socket se cierra de inmediato
        Thread.sleep(PAUSA_CIERRE_MS)
    }
}
