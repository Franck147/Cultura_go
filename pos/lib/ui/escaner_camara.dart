import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

Future<String?> escanearCodigoConCamara(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _HojaEscaner(),
  );
}

class _HojaEscaner extends StatefulWidget {
  const _HojaEscaner();

  @override
  State<_HojaEscaner> createState() => _HojaEscanerState();
}

class _HojaEscanerState extends State<_HojaEscaner> {
  final _manual = TextEditingController();
  MobileScannerController? _ctrl;
  bool _linterna = false;
  bool _cerrando = false;

  bool get _soportaCamara =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (_soportaCamara) {
      _ctrl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    _manual.dispose();
    super.dispose();
  }

  void _emitir(String codigo) {
    final limpio = codigo.trim();
    if (_cerrando || limpio.isEmpty || !mounted) return;
    _cerrando = true;
    Navigator.of(context).pop(limpio);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_scanner, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Escanear código de barras', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ),
              if (_ctrl != null)
                IconButton(
                  tooltip: 'Linterna',
                  icon: Icon(_linterna ? Icons.flash_on : Icons.flash_off),
                  onPressed: () async {
                    await _ctrl!.toggleTorch();
                    if (mounted) setState(() => _linterna = !_linterna);
                  },
                ),
              IconButton(
                tooltip: 'Cerrar',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_soportaCamara && _ctrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 260,
                child: MobileScanner(
                  controller: _ctrl,
                  onDetect: (cap) {
                    for (final b in cap.barcodes) {
                      final raw = b.rawValue;
                      if (raw != null && raw.trim().isNotEmpty) {
                        _emitir(raw);
                        return;
                      }
                    }
                  },
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade400),
              ),
              child: const Column(
                children: [
                  Icon(Icons.usb, size: 34),
                  SizedBox(height: 8),
                  Text(
                    'En escritorio utiliza tu lector de código de barras USB/Bluetooth o ingresa el código manualmente abajo.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manual,
                  decoration: const InputDecoration(
                    labelText: 'Código manual / SKU / barras',
                    prefixIcon: Icon(Icons.qr_code),
                  ),
                  onSubmitted: _emitir,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _emitir(_manual.text),
                child: const Text('Usar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
