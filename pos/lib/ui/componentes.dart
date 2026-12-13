import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../datos/api.dart';
import '../nucleo/dinero.dart';
import '../nucleo/reducir_foto.dart';
import 'tema.dart';

const curvaCultura = Cubic(0.22, 1, 0.36, 1);

class EntradaAnimada extends StatefulWidget {
  const EntradaAnimada({super.key, required this.child, this.retardo = Duration.zero});
  final Widget child;
  final Duration retardo;

  @override
  State<EntradaAnimada> createState() => _EntradaAnimadaState();
}

class _EntradaAnimadaState extends State<EntradaAnimada> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacidad;
  late final Animation<Offset> _despl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
    final curva = CurvedAnimation(parent: _ctrl, curve: curvaCultura);
    _opacidad = curva;
    _despl = Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(curva);
    if (widget.retardo == Duration.zero) {
      _ctrl.forward();
    } else {
      Future.delayed(widget.retardo, () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(
      opacity: _opacidad,
      child: SlideTransition(position: _despl, child: widget.child),
    );
  }
}

enum TonoInsignia { verde, ambar, rojo, azul, gris }

class InsigniaCultura extends StatelessWidget {
  const InsigniaCultura({super.key, required this.texto, this.tono = TonoInsignia.gris});
  final String texto;
  final TonoInsignia tono;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final (fondo, ink, borde) = switch (tono) {
      TonoInsignia.verde => (p.verdeFondo, p.verdeTexto, p.verdeBorde),
      TonoInsignia.ambar => (p.ambarFondo, p.ambarTexto, p.ambarBorde),
      TonoInsignia.rojo => (p.rojoFondo, p.rojoTexto, p.rojoBorde),
      TonoInsignia.azul => (p.azulFondo, p.azulTexto, p.azulBorde),
      TonoInsignia.gris => (p.grisFondo, p.grisTexto, p.grisBorde),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borde),
      ),
      child: Text(texto, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ink)),
    );
  }
}

class TarjetaCultura extends StatelessWidget {
  const TarjetaCultura({super.key, this.titulo, this.acciones, required this.child, this.padding = const EdgeInsets.all(16)});
  final String? titulo;
  final Widget? acciones;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Container(
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (titulo != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
              child: Row(
                children: [
                  Expanded(child: Text(titulo!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.tinta))),
                  ?acciones,
                ],
              ),
            ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

enum TonoVariacion { sube, baja, neutro }

/// Comparación de un KPI con un período anterior, p. ej. «12% sobre ayer».
class VariacionKpi {
  const VariacionKpi(this.texto, this.tono);
  final String texto;
  final TonoVariacion tono;
}

class KpiCultura extends StatelessWidget {
  const KpiCultura({super.key, required this.etiqueta, required this.valor, this.detalle, this.icono, this.variacion, this.serie});
  final String etiqueta, valor;
  final String? detalle;
  final IconData? icono;
  final VariacionKpi? variacion;

  /// Valores recientes (del más antiguo al más nuevo) para el minigráfico.
  final List<double>? serie;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final v = variacion;
    final (fondoV, tintaV, iconoV) = switch (v?.tono) {
      TonoVariacion.sube => (p.verdeFondo, p.verdeTexto, Icons.north_east),
      TonoVariacion.baja => (p.rojoFondo, p.rojoTexto, Icons.south_east),
      _ => (p.superficieAlt, p.tenue, null),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(etiqueta, style: TextStyle(fontSize: 13, color: p.tenue), maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (icono != null) Icon(icono, size: 17, color: p.marca),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  valor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: p.tinta,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (serie != null && serie!.length > 1) ...[
                const SizedBox(width: 8),
                MiniGrafico(valores: serie!, etiqueta: 'Evolución de ${etiqueta.toLowerCase()}'),
              ],
            ],
          ),
          if (v != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: fondoV, borderRadius: BorderRadius.circular(6)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (iconoV != null) ...[Icon(iconoV, size: 12, color: tintaV), const SizedBox(width: 3)],
                  Flexible(
                    child: Text(v.texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tintaV)),
                  ),
                ],
              ),
            ),
          ],
          if (detalle != null) ...[
            const SizedBox(height: 4),
            Text(detalle!, style: TextStyle(fontSize: 12, color: p.tenue), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }
}

class EncabezadoSeccion extends StatelessWidget {
  const EncabezadoSeccion({super.key, required this.titulo, this.descripcion, this.acciones});
  final String titulo;
  final String? descripcion;
  final List<Widget>? acciones;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: p.tinta)),
            if (descripcion != null) ...[
              const SizedBox(height: 2),
              Text(descripcion!, style: TextStyle(fontSize: 13, color: p.tenue)),
            ],
          ],
        ),
        if (acciones != null && acciones!.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: acciones!),
      ],
    );
  }
}

class EstadoVacio extends StatelessWidget {
  const EstadoVacio({super.key, required this.texto, this.icono = Icons.inbox_outlined, this.titulo, this.accion});
  final String texto;
  final IconData icono;

  /// Con título, el estado vacío invita a actuar: título + descripción + acción.
  final String? titulo;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    if (titulo == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 32, color: p.tenue),
              const SizedBox(height: 8),
              Text(texto, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.tenue)),
              if (accion != null) ...[const SizedBox(height: 10), accion!],
            ],
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: p.marcaSuave, shape: BoxShape.circle),
                child: Icon(icono, size: 22, color: p.marca),
              ),
              const SizedBox(height: 12),
              Text(titulo!, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.tinta)),
              const SizedBox(height: 4),
              Text(texto, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.tenue, height: 1.4)),
              if (accion != null) ...[const SizedBox(height: 16), accion!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Hace pulsar suavemente a su contenido mientras carga (se desactiva con «reducir movimiento»).
class PulsoEsqueleto extends StatefulWidget {
  const PulsoEsqueleto({super.key, required this.child});
  final Widget child;

  @override
  State<PulsoEsqueleto> createState() => _PulsoEsqueletoState();
}

class _PulsoEsqueletoState extends State<PulsoEsqueleto> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final Animation<double> _opacidad = Tween<double>(begin: 1, end: 0.45).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 0;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contenido = Semantics(label: 'Cargando', child: ExcludeSemantics(child: widget.child));
    if (MediaQuery.disableAnimationsOf(context)) return contenido;
    return FadeTransition(opacity: _opacidad, child: contenido);
  }
}

/// Bloque gris de un esqueleto de carga. Úsalo dentro de [PulsoEsqueleto].
class BloqueEsqueleto extends StatelessWidget {
  const BloqueEsqueleto({super.key, this.ancho, this.alto = 12, this.radio = 6});
  final double? ancho;
  final double alto;
  final double radio;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ancho,
      height: alto,
      decoration: BoxDecoration(color: context.paleta.superficieAlt, borderRadius: BorderRadius.circular(radio)),
    );
  }
}

/// Esqueleto con forma de lista (título, subtítulo y monto) para la carga inicial de pantallas.
class EsqueletoLista extends StatelessWidget {
  const EsqueletoLista({super.key, this.filas = 6});
  final int filas;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    const anchos = [0.7, 0.5, 0.62, 0.4, 0.55, 0.66];
    return PulsoEsqueleto(
      child: Column(
        children: [
          for (var i = 0; i < filas; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(border: i == filas - 1 ? null : Border(bottom: BorderSide(color: p.borde))),
              child: LayoutBuilder(
                builder: (_, box) => Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BloqueEsqueleto(ancho: box.maxWidth * anchos[i % anchos.length], alto: 13),
                          const SizedBox(height: 7),
                          BloqueEsqueleto(ancho: box.maxWidth * 0.3, alto: 10),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    const BloqueEsqueleto(ancho: 64, alto: 13),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Línea pequeña de tendencia para tarjetas KPI. El último punto se resalta.
class MiniGrafico extends StatelessWidget {
  const MiniGrafico({super.key, required this.valores, required this.etiqueta, this.ancho = 72, this.alto = 28});
  final List<double> valores;
  final String etiqueta;
  final double ancho, alto;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final sinAnimacion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: etiqueta,
      image: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: sinAnimacion ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: curvaCultura,
        builder: (_, progreso, _) => CustomPaint(
          size: Size(ancho, alto),
          painter: _PintorMiniGrafico(valores, progreso, p.marca, p.superficie),
        ),
      ),
    );
  }
}

class _PintorMiniGrafico extends CustomPainter {
  _PintorMiniGrafico(this.valores, this.progreso, this.color, this.fondo);
  final List<double> valores;
  final double progreso;
  final Color color, fondo;

  @override
  void paint(Canvas canvas, Size size) {
    const margen = 3.0;
    final maximo = valores.reduce((a, b) => a > b ? a : b);
    final minimo = valores.reduce((a, b) => a < b ? a : b);
    final rango = (maximo - minimo) == 0 ? 1 : maximo - minimo;
    final puntos = [
      for (var i = 0; i < valores.length; i++)
        Offset(
          margen + i / (valores.length - 1) * (size.width - margen * 2),
          size.height - margen - (valores[i] - minimo) / rango * (size.height - margen * 2),
        ),
    ];
    final camino = Path()..moveTo(puntos.first.dx, puntos.first.dy);
    for (final pt in puntos.skip(1)) {
      camino.lineTo(pt.dx, pt.dy);
    }
    final trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final m in camino.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * progreso), trazo);
    }
    if (progreso >= 0.95) {
      canvas.drawCircle(puntos.last, 4, Paint()..color = fondo);
      canvas.drawCircle(puntos.last, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_PintorMiniGrafico old) =>
      old.progreso != progreso || old.color != color || old.fondo != fondo || !identical(old.valores, valores);
}

class BannerAviso extends StatelessWidget {
  const BannerAviso({super.key, required this.texto, this.tono = TonoInsignia.ambar, this.icono = Icons.info_outline, this.accion});
  final String texto;
  final TonoInsignia tono;
  final IconData icono;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final (fondo, ink, borde) = switch (tono) {
      TonoInsignia.verde => (p.verdeFondo, p.verdeTexto, p.verdeBorde),
      TonoInsignia.ambar => (p.ambarFondo, p.ambarTexto, p.ambarBorde),
      TonoInsignia.rojo => (p.rojoFondo, p.rojoTexto, p.rojoBorde),
      TonoInsignia.azul => (p.azulFondo, p.azulTexto, p.azulBorde),
      TonoInsignia.gris => (p.grisFondo, p.grisTexto, p.grisBorde),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borde),
      ),
      child: Row(
        children: [
          Icon(icono, size: 18, color: ink),
          const SizedBox(width: 10),
          Expanded(child: Text(texto, style: TextStyle(fontSize: 13, color: ink))),
          if (accion != null) ...[const SizedBox(width: 8), accion!],
        ],
      ),
    );
  }
}

class ImagenRed extends StatelessWidget {
  const ImagenRed({super.key, required this.api, this.url, this.tamano = 42, this.radio = 8});
  final Api api;
  final String? url;
  final double tamano;
  final double radio;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final src = api.urlAsset(url);
    final vacio = Container(
      width: tamano,
      height: tamano,
      decoration: BoxDecoration(
        color: p.superficieAlt,
        borderRadius: BorderRadius.circular(radio),
        border: Border.all(color: p.borde),
      ),
      child: Icon(Icons.image_not_supported_outlined, size: tamano * 0.42, color: p.tenue),
    );
    if (src == null) return vacio;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radio),
      child: Image.network(
        src,
        width: tamano,
        height: tamano,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => vacio,
      ),
    );
  }
}

class DatoGrafico {
  const DatoGrafico({required this.etiqueta, required this.valor, this.nota});
  final String etiqueta;
  final double valor;
  final String? nota;
}

class GraficoColumnas extends StatelessWidget {
  const GraficoColumnas({super.key, required this.datos});
  final List<DatoGrafico> datos;

  @override
  Widget build(BuildContext context) {
    if (datos.isEmpty) return const EstadoVacio(texto: 'Sin datos en el período');
    final p = context.paleta;
    final max = datos.fold<double>(1, (m, d) => d.valor > m ? d.valor : m);

    Widget columna(DatoGrafico d) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (d.valor > 0)
                Text(
                  'S/${d.valor.toStringAsFixed(0)}',
                  style: TextStyle(fontSize: 10, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              else
                const SizedBox(height: 14),
              const SizedBox(height: 4),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: d.valor <= 0 ? 2 : ((d.valor / max) * 116).clamp(4, 116)),
                duration: const Duration(milliseconds: 350),
                curve: curvaCultura,
                builder: (_, h, _) => Container(
                  width: 22,
                  height: h,
                  decoration: BoxDecoration(
                    color: d.valor <= 0 ? p.borde : p.marca,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(d.etiqueta, style: TextStyle(fontSize: 11, color: p.tenue), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        );

    return LayoutBuilder(
      builder: (_, c) {
        final minPorBarra = datos.length > 8 ? 44.0 : 0.0;
        final anchoMinimo = datos.length * minPorBarra;
        if (anchoMinimo > c.maxWidth) {
          return SizedBox(
            height: 175,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final d in datos) SizedBox(width: 44, child: columna(d)),
                ],
              ),
            ),
          );
        }
        return SizedBox(
          height: 175,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [for (final d in datos) Expanded(child: columna(d))],
          ),
        );
      },
    );
  }
}

class GraficoBarras extends StatelessWidget {
  const GraficoBarras({super.key, required this.datos});
  final List<DatoGrafico> datos;

  @override
  Widget build(BuildContext context) {
    if (datos.isEmpty) return const EstadoVacio(texto: 'Sin datos');
    final p = context.paleta;
    final max = datos.fold<double>(1, (m, d) => d.valor > m ? d.valor : m);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final d in datos)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        d.nota != null ? '${d.etiqueta} · ${d.nota}' : d.etiqueta,
                        style: TextStyle(fontSize: 13, color: p.tinta),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'S/ ${d.valor.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 8,
                    color: p.superficieAlt,
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: (d.valor / max).clamp(0.0, 1.0)),
                      duration: const Duration(milliseconds: 350),
                      curve: curvaCultura,
                      builder: (_, pct, _) => FractionallySizedBox(
                        widthFactor: pct,
                        child: Container(height: 8, color: p.marca),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Diálogo responsivo pensado para tablet y escritorio: usa el ancho real de pantalla
/// sin apretar ni cortar etiquetas, con cabecera fija, cuerpo desplazable y pie de acciones.
class DialogoCultura extends StatelessWidget {
  const DialogoCultura({
    super.key,
    required this.titulo,
    this.subtitulo,
    required this.cuerpo,
    this.acciones = const [],
    this.maxAncho = 680,
    this.maxAltoRatio = 0.90,
    this.desplazable = true,
    this.alCerrar,
  });

  final String titulo;
  final String? subtitulo;
  final Widget cuerpo;
  final List<Widget> acciones;
  final double maxAncho;
  final double maxAltoRatio;
  final bool desplazable;
  final VoidCallback? alCerrar;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final tam = MediaQuery.sizeOf(context);
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    final margenH = tam.width < 600 ? 10.0 : 24.0;
    final ancho = math.min(maxAncho, tam.width - margenH * 2);
    final altoMax = math.max(240.0, (tam.height - teclado) * maxAltoRatio);

    return Dialog(
      insetPadding: EdgeInsets.symmetric(horizontal: margenH, vertical: 16),
      backgroundColor: p.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.borde),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: ancho, minWidth: math.min(ancho, 320), maxHeight: altoMax),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
              decoration: BoxDecoration(
                color: p.superficieAlt,
                border: Border(bottom: BorderSide(color: p.borde)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(titulo, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.tinta)),
                        if (subtitulo != null && subtitulo!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(subtitulo!, style: TextStyle(fontSize: 12.5, color: p.tenue)),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: alCerrar ?? () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
            Flexible(
              fit: FlexFit.loose,
              child: desplazable
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: cuerpo,
                    )
                  : Padding(
                      padding: const EdgeInsets.all(20),
                      child: cuerpo,
                    ),
            ),
            if (acciones.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: p.superficieAlt,
                  border: Border(top: BorderSide(color: p.borde)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 8,
                  children: acciones,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Coloca dos campos lado a lado cuando el ancho disponible lo permite (>= 500 px)
/// y los apila automáticamente en pantallas estrechas.
class FilaResponsiva extends StatelessWidget {
  const FilaResponsiva({super.key, required this.hijos, this.espacio = 12, this.umbral = 500});
  final List<Widget> hijos;
  final double espacio;
  final double umbral;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth < umbral || hijos.length <= 1) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < hijos.length; i++) ...[
                if (i > 0) SizedBox(height: espacio),
                hijos[i],
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < hijos.length; i++) ...[
              if (i > 0) SizedBox(width: espacio),
              Expanded(child: hijos[i]),
            ],
          ],
        );
      },
    );
  }
}

class ImagenPendiente {
  const ImagenPendiente({this.bytes, this.nombre, this.urlRemota});
  final Uint8List? bytes;
  final String? nombre;
  final String? urlRemota;
}

class ImagenGuardada {
  const ImagenGuardada({required this.id, required this.url, this.esPrincipal = false, this.orden = 1});
  final String id;
  final String url;
  final bool esPrincipal;
  final int orden;
}

/// Selector de imágenes de producto/combo para tableta y escritorio (cámara, galería o URL).
/// Si [productoId] es null (alta nueva), mantiene cola local y expone [onCambioPendientes];
/// si [productoId] existe, sube y elimina directamente contra `/productos/{id}/imagenes`.
/// Cada producto lleva una sola foto.
const maxFotosProducto = 1;

class SelectorImagenesProducto extends StatefulWidget {
  const SelectorImagenesProducto({
    super.key,
    required this.api,
    this.productoId,
    this.iniciales = const [],
    this.pendientes = const [],
    this.onCambioPendientes,
    this.onCambioGuardadas,
  });

  final Api api;
  final String? productoId;
  final List<ImagenGuardada> iniciales;
  final List<ImagenPendiente> pendientes;
  final ValueChanged<List<ImagenPendiente>>? onCambioPendientes;
  final ValueChanged<List<ImagenGuardada>>? onCambioGuardadas;

  /// Sube las fotos encoladas tras crear un producto nuevo.
  static Future<int> subirPendientes(Api api, String productoId, List<ImagenPendiente> lista) async {
    var fallidas = 0;
    for (var i = 0; i < lista.length && i < maxFotosProducto; i++) {
      final item = lista[i];
      try {
        if (item.bytes != null) {
          final fd = FormData.fromMap({
            'archivo': MultipartFile.fromBytes(item.bytes!, filename: item.nombre ?? 'foto_${i + 1}.jpg'),
            'orden': '${i + 1}',
          });
          await api.postMultipart('/productos/$productoId/imagenes', fd);
        } else if (item.urlRemota != null && item.urlRemota!.trim().isNotEmpty) {
          await api.post('/productos/$productoId/imagenes', {
            'url': item.urlRemota!.trim(),
            'orden': i + 1,
          });
        }
      } catch (_) {
        fallidas++;
      }
    }
    return fallidas;
  }

  @override
  State<SelectorImagenesProducto> createState() => _SelectorImagenesProductoState();
}

class _SelectorImagenesProductoState extends State<SelectorImagenesProducto> {
  final _picker = ImagePicker();
  late List<ImagenGuardada> _guardadas = [...widget.iniciales];
  late List<ImagenPendiente> _pendientes = [...widget.pendientes];
  bool _subiendo = false;

  @override
  void didUpdateWidget(covariant SelectorImagenesProducto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.iniciales, widget.iniciales)) {
      _guardadas = [...widget.iniciales];
    }
    if (!identical(oldWidget.pendientes, widget.pendientes)) {
      _pendientes = [...widget.pendientes];
    }
  }

  int get _totalFotos => _guardadas.length + _pendientes.length;

  Future<void> _tomarOSeleccionar(ImageSource fuente) async {
    if (_totalFotos >= maxFotosProducto) {
      avisar(context, 'Solo una foto por producto: quita la actual para cambiarla', error: true);
      return;
    }
    try {
      final xfile = await _picker.pickImage(source: fuente, maxWidth: 1000, maxHeight: 1000, imageQuality: 80);
      if (xfile == null || !mounted) return;
      // En Windows el selector no achica la foto: se reduce aquí en todos los equipos
      final bytes = await reducirFoto(await xfile.readAsBytes());
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) avisar(context, 'La imagen supera el límite de 5 MB', error: true);
        return;
      }
      if (widget.productoId == null) {
        setState(() => _pendientes = [..._pendientes, ImagenPendiente(bytes: bytes, nombre: xfile.name)]);
        widget.onCambioPendientes?.call(_pendientes);
        return;
      }
      setState(() => _subiendo = true);
      final fd = FormData.fromMap({
        'archivo': MultipartFile.fromBytes(bytes, filename: xfile.name),
        'orden': '${_guardadas.length + 1}',
      });
      final resp = await widget.api.postMultipart('/productos/${widget.productoId}/imagenes', fd);
      final nueva = ImagenGuardada(
        id: '${resp['id'] ?? ''}',
        url: '${resp['url'] ?? ''}',
        esPrincipal: resp['es_principal'] == true || _guardadas.isEmpty,
        orden: (resp['orden'] as int?) ?? (_guardadas.length + 1),
      );
      if (!mounted) return;
      setState(() {
        _guardadas = [..._guardadas, nueva];
        _subiendo = false;
      });
      widget.onCambioGuardadas?.call(_guardadas);
      avisar(context, 'Imagen subida');
    } catch (e) {
      if (mounted) {
        setState(() => _subiendo = false);
        avisarError(context, e);
      }
    }
  }

  Future<void> _agregarPorUrl() async {
    if (_totalFotos >= maxFotosProducto) {
      avisar(context, 'Solo una foto por producto: quita la actual para cambiarla', error: true);
      return;
    }
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Pegar URL de imagen'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'URL (https://...)', hintText: 'https://.../imagen.webp'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Agregar')),
        ],
      ),
    );
    ctrl.dispose();
    if (url == null || url.isEmpty || !mounted) return;
    if (widget.productoId == null) {
      setState(() => _pendientes = [..._pendientes, ImagenPendiente(urlRemota: url)]);
      widget.onCambioPendientes?.call(_pendientes);
      return;
    }
    try {
      setState(() => _subiendo = true);
      final resp = await widget.api.post('/productos/${widget.productoId}/imagenes', {
        'url': url,
        'orden': _guardadas.length + 1,
      });
      final nueva = ImagenGuardada(
        id: '${resp['id'] ?? ''}',
        url: '${resp['url'] ?? url}',
        esPrincipal: resp['es_principal'] == true || _guardadas.isEmpty,
        orden: (resp['orden'] as int?) ?? (_guardadas.length + 1),
      );
      if (!mounted) return;
      setState(() {
        _guardadas = [..._guardadas, nueva];
        _subiendo = false;
      });
      widget.onCambioGuardadas?.call(_guardadas);
    } catch (e) {
      if (mounted) {
        setState(() => _subiendo = false);
        avisarError(context, e);
      }
    }
  }

  Future<void> _eliminarGuardada(ImagenGuardada img) async {
    if (widget.productoId == null) return;
    try {
      setState(() => _subiendo = true);
      await widget.api.delete('/productos/${widget.productoId}/imagenes/${img.id}');
      if (!mounted) return;
      setState(() {
        _guardadas = _guardadas.where((x) => x.id != img.id).toList();
        _subiendo = false;
      });
      widget.onCambioGuardadas?.call(_guardadas);
    } catch (e) {
      if (mounted) {
        setState(() => _subiendo = false);
        avisarError(context, e);
      }
    }
  }

  void _quitarPendiente(int index) {
    setState(() {
      _pendientes = [
        for (var i = 0; i < _pendientes.length; i++)
          if (i != index) _pendientes[i],
      ];
    });
    widget.onCambioPendientes?.call(_pendientes);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.superficieAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.photo_library_outlined, size: 17, color: p.marca),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Foto del producto ($_totalFotos/$maxFotosProducto)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.tinta),
                ),
              ),
              if (_subiendo) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _subiendo ? null : () => _tomarOSeleccionar(ImageSource.gallery),
                icon: const Icon(Icons.photo_outlined, size: 16),
                label: const Text('Galería'),
              ),
              OutlinedButton.icon(
                onPressed: _subiendo ? null : () => _tomarOSeleccionar(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined, size: 16),
                label: const Text('Cámara'),
              ),
              OutlinedButton.icon(
                onPressed: _subiendo ? null : _agregarPorUrl,
                icon: const Icon(Icons.link, size: 16),
                label: const Text('URL'),
              ),
            ],
          ),
          if (_totalFotos > 0) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < _guardadas.length; i++)
                  _miniaturaFoto(
                    p,
                    principal: _guardadas[i].esPrincipal || i == 0,
                    hijo: ImagenRed(api: widget.api, url: _guardadas[i].url, tamano: 76, radio: 10),
                    alQuitar: _subiendo ? null : () => _eliminarGuardada(_guardadas[i]),
                  ),
                for (var i = 0; i < _pendientes.length; i++)
                  _miniaturaFoto(
                    p,
                    principal: _guardadas.isEmpty && i == 0,
                    hijo: _pendientes[i].bytes != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(_pendientes[i].bytes!, width: 76, height: 76, fit: BoxFit.cover),
                          )
                        : ImagenRed(api: widget.api, url: _pendientes[i].urlRemota, tamano: 76, radio: 10),
                    alQuitar: _subiendo ? null : () => _quitarPendiente(i),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniaturaFoto(
    PaletaCultura p, {
    required bool principal,
    required Widget hijo,
    required VoidCallback? alQuitar,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: principal ? p.marca : p.borde, width: principal ? 2 : 1),
          ),
          child: hijo,
        ),
        if (principal)
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: p.marca, borderRadius: BorderRadius.circular(4)),
              child: const Text('Principal', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ),
        Positioned(
          right: -6,
          top: -6,
          child: InkWell(
            onTap: alQuitar,
            borderRadius: BorderRadius.circular(99),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: p.rojoTexto,
                shape: BoxShape.circle,
                border: Border.all(color: p.superficie, width: 1.5),
              ),
              child: const Icon(Icons.close, size: 13, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}

/// Modal que muestra el stock de un producto y todas sus variantes desglosado en cada sucursal,
/// y permite agregar o fijar stock y stock mínimo por sucursal cuando el usuario tiene permiso.
class DialogoStockSucursales extends StatefulWidget {
  const DialogoStockSucursales({
    super.key,
    required this.api,
    required this.productoId,
    this.nombreInicial,
    this.alVerKardex,
    this.puedeAjustar = false,
    this.sucursalActivaId,
  });

  final Api api;
  final String productoId;
  final String? nombreInicial;
  final void Function(String skuId, String sku)? alVerKardex;
  final bool puedeAjustar;
  final String? sucursalActivaId;

  static Future<bool?> abrir(
    BuildContext context, {
    required Api api,
    required String productoId,
    String? nombreInicial,
    void Function(String skuId, String sku)? alVerKardex,
    bool puedeAjustar = false,
    String? sucursalActivaId,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => DialogoStockSucursales(
        api: api,
        productoId: productoId,
        nombreInicial: nombreInicial,
        alVerKardex: alVerKardex,
        puedeAjustar: puedeAjustar,
        sucursalActivaId: sucursalActivaId,
      ),
    );
  }

  @override
  State<DialogoStockSucursales> createState() => _DialogoStockSucursalesState();
}

class _DialogoStockSucursalesState extends State<DialogoStockSucursales> {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _prod;
  bool _cargando = true;
  bool _enviando = false;
  bool _algoGuardado = false;
  String? _error;
  String? _errorForm;

  String _modo = 'agregar'; // 'agregar' | 'fijar'
  bool _mostrarLote = false;
  DateTime? _loteVence;

  final _motivoCtrl = TextEditingController();
  final _loteCtrl = TextEditingController();
  final Map<String, TextEditingController> _cantCtrl = {};
  final Map<String, TextEditingController> _minCtrl = {};
  final Map<String, double> _factores = {};
  final Map<String, ({String varianteId, String nombre})> _primariaPorSku = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  @override
  void dispose() {
    _motivoCtrl.dispose();
    _loteCtrl.dispose();
    _limpiarControlesCelda();
    super.dispose();
  }

  void _limpiarControlesCelda() {
    for (final c in _cantCtrl.values) {
      c.dispose();
    }
    for (final c in _minCtrl.values) {
      c.dispose();
    }
    _cantCtrl.clear();
    _minCtrl.clear();
  }

  String _clave(String varianteId, String sucursalId) => '$varianteId:$sucursalId';

  double? _parsearNumero(String raw) {
    final limpio = raw.trim().replaceAll(',', '.');
    if (limpio.isEmpty) return null;
    if (!RegExp(r'^[+-]?\d+(\.\d+)?$').hasMatch(limpio)) return double.nan;
    final n = double.tryParse(limpio);
    return (n != null && n.isFinite) ? n : double.nan;
  }

  double _redondear3(double v) => (v * 1000).round() / 1000;

  String _fmtCantidad(double v) {
    final r = _redondear3(v);
    if (r == 0) return '0';
    var s = r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(3);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
      _errorForm = null;
    });
    try {
      final stockFut = widget.api.get('/productos/${widget.productoId}/stock-sucursales', sinSucursal: true);
      final prodFut = widget.api
          .get(
            '/productos/${widget.productoId}',
            sucursal: (widget.sucursalActivaId?.isNotEmpty ?? false) ? widget.sucursalActivaId : null,
          )
          .catchError((_) => <String, dynamic>{});

      final res = await Future.wait([stockFut, prodFut]);
      if (!mounted) return;
      final data = res[0];
      final prod = res[1];

      final factores = <String, double>{};
      for (final pv in (prod['variantes'] as List<dynamic>? ?? const []).whereType<Map>()) {
        final f = double.tryParse('${pv['factor_sku'] ?? '1'}'.replaceAll(',', '.'));
        factores['${pv['id'] ?? ''}'] = (f != null && f > 0) ? f : 1.0;
      }

      final variantes = (data['variantes'] as List<dynamic>? ?? const []).whereType<Map>().toList();
      final primariaPorSku = <String, ({String varianteId, String nombre})>{};
      for (final v in variantes) {
        final skuId = '${v['sku_id'] ?? ''}';
        if (skuId.isEmpty) continue;
        final vid = '${v['variante_id'] ?? ''}';
        final factor = factores[vid] ?? 1.0;
        final actual = primariaPorSku[skuId];
        final nombre = '${v['variante'] ?? ''}'.isNotEmpty ? '${v['variante']}' : 'Estándar';
        if (actual == null || (factor == 1.0 && (factores[actual.varianteId] ?? 1.0) != 1.0)) {
          primariaPorSku[skuId] = (varianteId: vid, nombre: nombre);
        }
      }

      _limpiarControlesCelda();
      _factores
        ..clear()
        ..addAll(factores);
      _primariaPorSku
        ..clear()
        ..addAll(primariaPorSku);

      for (final v in variantes) {
        final vid = '${v['variante_id'] ?? ''}';
        final skuId = '${v['sku_id'] ?? ''}';
        if (skuId.isEmpty || primariaPorSku[skuId]?.varianteId != vid) continue;
        for (final suc in (v['por_sucursal'] as List<dynamic>? ?? const []).whereType<Map>()) {
          final sid = '${suc['sucursal_id'] ?? ''}';
          final key = _clave(vid, sid);
          _cantCtrl[key] = TextEditingController(text: _modo == 'fijar' ? '${suc['disponible'] ?? '0'}' : '');
          _minCtrl[key] = TextEditingController(text: '${suc['stock_minimo'] ?? '0'}');
        }
      }

      setState(() {
        _data = data;
        _prod = prod.isEmpty ? null : prod;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _cargando = false;
          _error = ErrorApi.de(e).mensaje;
        });
      }
    }
  }

  void _cambiarModo(String nuevoModo) {
    if (_modo == nuevoModo) return;
    final variantes = (_data?['variantes'] as List<dynamic>? ?? const []).whereType<Map>().toList();
    setState(() {
      _modo = nuevoModo;
      _errorForm = null;
      for (final v in variantes) {
        final vid = '${v['variante_id'] ?? ''}';
        for (final suc in (v['por_sucursal'] as List<dynamic>? ?? const []).whereType<Map>()) {
          final sid = '${suc['sucursal_id'] ?? ''}';
          final ctrl = _cantCtrl[_clave(vid, sid)];
          if (ctrl != null) {
            ctrl.text = nuevoModo == 'fijar' ? '${suc['disponible'] ?? '0'}' : '';
          }
        }
      }
    });
  }

  bool _varianteEditable(Map v) {
    if (!widget.puedeAjustar) return false;
    final skuId = '${v['sku_id'] ?? ''}';
    if (skuId.isEmpty) return false;
    return _primariaPorSku[skuId]?.varianteId == '${v['variante_id'] ?? ''}';
  }

  ({int totalSucursales, bool hayCambios}) _resumenCambios() {
    if (!widget.puedeAjustar || _data == null) return (totalSucursales: 0, hayCambios: false);
    final sucursales = <String>{};
    final variantes = (_data?['variantes'] as List<dynamic>? ?? const []).whereType<Map>();
    for (final v in variantes) {
      if (!_varianteEditable(v)) continue;
      final vid = '${v['variante_id'] ?? ''}';
      for (final suc in (v['por_sucursal'] as List<dynamic>? ?? const []).whereType<Map>()) {
        final sid = '${suc['sucursal_id'] ?? ''}';
        final key = _clave(vid, sid);
        final rawCant = _cantCtrl[key]?.text ?? '';
        if (rawCant.trim().isNotEmpty) {
          final n = _parsearNumero(rawCant);
          if (n != null && !n.isNaN) {
            final actual = double.tryParse('${suc['disponible'] ?? '0'}') ?? 0;
            final diff = _modo == 'agregar' ? n : n - actual;
            if (diff.abs() > 1e-6) sucursales.add(sid);
          }
        }
        final rawMin = _minCtrl[key]?.text;
        if (rawMin != null) {
          final m = rawMin.trim().isEmpty ? 0.0 : _parsearNumero(rawMin);
          final actualMin = double.tryParse('${suc['stock_minimo'] ?? '0'}') ?? 0;
          if (m != null && !m.isNaN && (m - actualMin).abs() > 1e-6) {
            sucursales.add(sid);
          }
        }
      }
    }
    return (totalSucursales: sucursales.length, hayCambios: sucursales.isNotEmpty);
  }

  String _fmtFechaIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _guardar() async {
    if (_data == null || !widget.puedeAjustar || _enviando) return;
    setState(() => _errorForm = null);

    final ajustesPorSucursal = <String, ({String nombre, List<Map<String, dynamic>> detalles, List<String> claves})>{};
    final minimosACambiar = <({String sucursalId, String skuId, String stockMinimo, String clave})>[];
    final nombresSucursal = <String, String>{};

    final loteTrim = _loteCtrl.text.trim();
    final loteObj = loteTrim.isNotEmpty
        ? <String, dynamic>{
            'codigo': loteTrim,
            if (_loteVence != null) 'fecha_vencimiento': _fmtFechaIso(_loteVence!),
          }
        : null;

    final variantes = (_data?['variantes'] as List<dynamic>? ?? const []).whereType<Map>();
    for (final v in variantes) {
      if (!_varianteEditable(v)) continue;
      final vid = '${v['variante_id'] ?? ''}';
      final skuId = '${v['sku_id'] ?? ''}';
      final factor = _factores[vid] ?? 1.0;
      final etiquetaVar = '${v['variante'] ?? ''}'.isNotEmpty ? '${v['variante']}' : 'Estándar';

      for (final suc in (v['por_sucursal'] as List<dynamic>? ?? const []).whereType<Map>()) {
        final sid = '${suc['sucursal_id'] ?? ''}';
        final sucNombre = '${suc['sucursal'] ?? 'Sucursal'}';
        nombresSucursal[sid] = sucNombre;
        final key = _clave(vid, sid);

        final rawCant = _cantCtrl[key]?.text ?? '';
        if (rawCant.trim().isNotEmpty) {
          final val = _parsearNumero(rawCant);
          if (val == null || val.isNaN) {
            setState(() => _errorForm = 'Cantidad inválida para $etiquetaVar en $sucNombre.');
            return;
          }
          if (_modo == 'fijar' && val < 0) {
            setState(() => _errorForm = 'El stock final en $sucNombre no puede ser negativo.');
            return;
          }
          final actual = double.tryParse('${suc['disponible'] ?? '0'}') ?? 0;
          final diff = _modo == 'agregar' ? val : val - actual;
          if (diff.abs() > 1e-6) {
            final grupo = ajustesPorSucursal[sid] ?? (nombre: sucNombre, detalles: <Map<String, dynamic>>[], claves: <String>[]);
            if (_modo == 'agregar') {
              final diffBase = _redondear3(diff * factor);
              if (diffBase != 0) {
                grupo.detalles.add({
                  'sku_id': skuId,
                  'diferencia': _fmtCantidad(diffBase),
                  if (diffBase > 0 && loteObj != null) 'lote': loteObj,
                });
                grupo.claves.add(key);
              }
            } else {
              final fisicaBase = _redondear3(val * factor);
              grupo.detalles.add({
                'sku_id': skuId,
                'cantidad_fisica': _fmtCantidad(fisicaBase),
                'lote': ?loteObj,
              });
              grupo.claves.add(key);
            }
            if (grupo.detalles.isNotEmpty) {
              ajustesPorSucursal[sid] = grupo;
            }
          }
        }

        final rawMin = _minCtrl[key]?.text;
        if (rawMin != null) {
          final valMin = rawMin.trim().isEmpty ? 0.0 : _parsearNumero(rawMin);
          if (valMin == null || valMin.isNaN || valMin < 0) {
            setState(() => _errorForm = 'El stock mínimo en $sucNombre debe ser mayor o igual a 0.');
            return;
          }
          final actualMin = double.tryParse('${suc['stock_minimo'] ?? '0'}') ?? 0;
          if ((valMin - actualMin).abs() > 1e-6) {
            final minBase = _redondear3(valMin * factor);
            minimosACambiar.add((
              sucursalId: sid,
              skuId: skuId,
              stockMinimo: _fmtCantidad(minBase),
              clave: key,
            ));
          }
        }
      }
    }

    if (ajustesPorSucursal.isEmpty && minimosACambiar.isEmpty) {
      setState(() => _errorForm = 'Ingresa al menos un cambio de stock o stock mínimo.');
      return;
    }

    final sucursalesOrdenadas = <String>{
      ...ajustesPorSucursal.keys,
      ...minimosACambiar.map((m) => m.sucursalId),
    }.toList();

    setState(() => _enviando = true);
    final clavesStockGuardadas = <String>[];
    final sucursalesOk = <String>[];

    try {
      for (final sid in sucursalesOrdenadas) {
        final ajuste = ajustesPorSucursal[sid];
        if (ajuste != null && ajuste.detalles.isNotEmpty) {
          final motivoTxt = _motivoCtrl.text.trim();
          await widget.api.post(
            '/inventario/ajustes',
            {
              'id': const Uuid().v7(),
              'tipo': _modo == 'agregar' ? 'AJUSTE' : 'CONTEO_FISICO',
              'motivo': motivoTxt.isNotEmpty
                  ? motivoTxt
                  : (_modo == 'agregar' ? 'Actualización de stock por sucursal' : 'Conteo de stock por sucursal'),
              'aplicar': true,
              'detalles': ajuste.detalles,
            },
            sucursal: sid,
          );
          clavesStockGuardadas.addAll(ajuste.claves);
        }

        for (final m in minimosACambiar.where((x) => x.sucursalId == sid)) {
          await widget.api.patch(
            '/inventario/stock/${m.skuId}',
            {'stock_minimo': m.stockMinimo},
            sucursal: sid,
          );
        }

        sucursalesOk.add(nombresSucursal[sid] ?? sid);
      }

      if (!mounted) return;
      avisar(
        context,
        sucursalesOk.length == 1
            ? 'Stock actualizado en ${sucursalesOk.first}'
            : 'Stock actualizado en ${sucursalesOk.length} sucursales',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final err = ErrorApi.de(e);
      final mencionaLote = err.mensaje.toLowerCase().contains('lote') ||
          err.campos.any((c) => c.toLowerCase().contains('lote'));
      final sedeFallida = sucursalesOrdenadas.length > sucursalesOk.length
          ? nombresSucursal[sucursalesOrdenadas[sucursalesOk.length]]
          : null;

      setState(() {
        _enviando = false;
        if (mencionaLote) _mostrarLote = true;
        if (sucursalesOk.isNotEmpty) _algoGuardado = true;
        for (final k in clavesStockGuardadas) {
          _cantCtrl[k]?.text = '';
        }
        _errorForm = sedeFallida != null ? 'Error en $sedeFallida: ${err.mensaje}' : err.mensaje;
      });
    }
  }

  TonoInsignia _tonoEstado(String estado) => switch (estado.toUpperCase()) {
        'OK' => TonoInsignia.verde,
        'BAJO' => TonoInsignia.ambar,
        'SIN_STOCK' || 'AGOTADO' => TonoInsignia.rojo,
        _ => TonoInsignia.gris,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final variantes = (_data?['variantes'] as List<dynamic>? ?? const []).whereType<Map>().toList();
    final titulo = '${_data?['producto'] ?? widget.nombreInicial ?? 'Stock por sucursal'}';
    final imagenUrl = _data?['imagen_url'] as String?;
    final hayEditable = variantes.any(_varianteEditable);
    final resumen = _resumenCambios();
    final tipoProd = '${_prod?['tipo'] ?? ''}';
    final unidadProd = '${_prod?['unidad_medida'] ?? ''}';

    return DialogoCultura(
      maxAncho: 760,
      titulo: titulo,
      subtitulo: widget.puedeAjustar
          ? 'Consulta y actualiza el stock en cada una de tus sucursales'
          : 'Disponibilidad consolidada en todas tus sucursales',
      alCerrar: () => Navigator.pop(context, _algoGuardado),
      cuerpo: _cargando
          ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()))
          : _error != null
              ? BannerAviso(
                  texto: _error!,
                  tono: TonoInsignia.rojo,
                  icono: Icons.error_outline,
                  accion: TextButton(onPressed: _cargar, child: const Text('Reintentar')),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ImagenRed(api: widget.api, url: imagenUrl, tamano: 50, radio: 10),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(titulo, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: p.tinta)),
                                const SizedBox(height: 2),
                                Text(
                                  '${variantes.length} variante(s) configurada(s)'
                                  '${unidadProd.isNotEmpty ? ' · Unidad: $unidadProd' : ''}',
                                  style: TextStyle(fontSize: 12.5, color: p.tenue),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (widget.puedeAjustar && hayEditable)
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(value: 'agregar', label: Text('Agregar / quitar (+/-)')),
                              ButtonSegment(value: 'fijar', label: Text('Fijar stock exacto')),
                            ],
                            selected: {_modo},
                            onSelectionChanged: (sel) => _cambiarModo(sel.first),
                          ),
                      ],
                    ),
                    if (widget.puedeAjustar && hayEditable) ...[
                      const SizedBox(height: 8),
                      Text(
                        _modo == 'agregar'
                            ? 'Escribe cuántas unidades sumar (ej. 10) o restar (ej. -2) en cada sucursal.'
                            : 'Escribe el stock final que debe quedar en cada sucursal (conteo físico).',
                        style: TextStyle(fontSize: 12, color: p.tenue),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (variantes.isEmpty)
                      const EstadoVacio(texto: 'Este producto no tiene variantes registradas.')
                    else
                      for (final v in variantes) ...[
                        Builder(builder: (_) {
                          final vid = '${v['variante_id'] ?? ''}';
                          final skuId = '${v['sku_id'] ?? ''}';
                          final editable = _varianteEditable(v);
                          final factor = _factores[vid] ?? 1.0;
                          final primaria = skuId.isNotEmpty ? _primariaPorSku[skuId] : null;
                          final comparteSku = skuId.isNotEmpty && primaria != null && primaria.varianteId != vid;
                          final porSuc = (v['por_sucursal'] as List<dynamic>? ?? const []).whereType<Map>().toList();

                          final totalActual = double.tryParse('${v['total_disponible'] ?? '0'}') ?? 0;
                          var totalProy = totalActual;
                          var hayCambioVar = false;
                          if (editable) {
                            totalProy = 0;
                            for (final suc in porSuc) {
                              final sid = '${suc['sucursal_id'] ?? ''}';
                              final actual = double.tryParse('${suc['disponible'] ?? '0'}') ?? 0;
                              final raw = _cantCtrl[_clave(vid, sid)]?.text ?? '';
                              final n = raw.trim().isEmpty ? null : _parsearNumero(raw);
                              if (n == null || n.isNaN) {
                                totalProy += actual;
                              } else {
                                final nuevo = _modo == 'agregar' ? actual + n : n;
                                if ((nuevo - actual).abs() > 1e-6) hayCambioVar = true;
                                totalProy += nuevo;
                              }
                            }
                          }

                          return Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: p.superficieAlt,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: p.borde),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${v['variante'] ?? 'Estándar'}',
                                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.tinta),
                                          ),
                                          Text(
                                            'SKU: ${v['sku'] ?? '—'}${factor != 1.0 ? ' · 1 und. = ${_fmtCantidad(factor)} und. base' : ''}',
                                            style: TextStyle(fontSize: 12, color: p.tenue),
                                          ),
                                        ],
                                      ),
                                    ),
                                    InsigniaCultura(
                                      texto: hayCambioVar
                                          ? 'Total: ${_fmtCantidad(totalActual)} → ${_fmtCantidad(totalProy)}'
                                          : 'Total: ${v['total_disponible'] ?? '0'}',
                                      tono: _tonoEstado('${v['estado_global'] ?? ''}'),
                                    ),
                                    if (widget.alVerKardex != null && skuId.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      TextButton.icon(
                                        onPressed: () {
                                          Navigator.pop(context, _algoGuardado);
                                          widget.alVerKardex!(skuId, '${v['sku'] ?? ''}');
                                        },
                                        icon: const Icon(Icons.history, size: 16),
                                        label: const Text('Kardex'),
                                      ),
                                    ],
                                  ],
                                ),
                                if (skuId.isEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    tipoProd == 'COMBO'
                                        ? 'Los combos calculan su stock automáticamente a partir de sus componentes.'
                                        : 'Este producto no maneja stock directo.',
                                    style: TextStyle(fontSize: 12, color: p.tenue),
                                  ),
                                ],
                                if (comparteSku) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Comparte SKU (${v['sku']}) con ${primaria.nombre}. Actualiza su stock en esa presentación.',
                                    style: TextStyle(fontSize: 12, color: p.tenue),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                for (final suc in porSuc)
                                  Builder(builder: (_) {
                                    final sid = '${suc['sucursal_id'] ?? ''}';
                                    final key = _clave(vid, sid);
                                    final esActual = widget.sucursalActivaId != null && sid == widget.sucursalActivaId;
                                    final actual = double.tryParse('${suc['disponible'] ?? '0'}') ?? 0;
                                    final rawCant = _cantCtrl[key]?.text ?? '';
                                    final parsedCant = rawCant.trim().isEmpty ? null : _parsearNumero(rawCant);
                                    final cantInvalida = (parsedCant != null && parsedCant.isNaN) ||
                                        (_modo == 'fijar' && parsedCant != null && parsedCant < 0);
                                    final nuevo = (parsedCant != null && !parsedCant.isNaN)
                                        ? _redondear3(_modo == 'agregar' ? actual + parsedCant : parsedCant)
                                        : null;
                                    final diff = nuevo != null ? _redondear3(nuevo - actual) : 0.0;

                                    final infoSuc = Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Icon(Icons.storefront_outlined, size: 17, color: p.marca),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: 6,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Text('${suc['sucursal'] ?? 'Sucursal'}',
                                                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.tinta)),
                                                  if (esActual)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                      decoration: BoxDecoration(
                                                        color: p.marcaSuave,
                                                        borderRadius: BorderRadius.circular(4),
                                                      ),
                                                      child: Text('actual',
                                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: p.marca)),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Text('Stock: ${suc['disponible'] ?? '0'}',
                                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.tinta)),
                                                  InsigniaCultura(
                                                    texto: '${suc['estado_stock'] ?? ''}',
                                                    tono: _tonoEstado('${suc['estado_stock'] ?? ''}'),
                                                  ),
                                                  if (!editable)
                                                    Text('Mín: ${suc['stock_minimo'] ?? '0'}',
                                                        style: TextStyle(fontSize: 11.5, color: p.tenue)),
                                                  if ('${suc['ubicacion'] ?? ''}'.isNotEmpty)
                                                    Text('Ubic.: ${suc['ubicacion']}',
                                                        style: TextStyle(fontSize: 11.5, color: p.tenue)),
                                                  if (suc['costo_promedio'] != null)
                                                    Text('Costo prom: ${Dinero.mostrar(Dinero.leer(suc['costo_promedio']) ?? 0)}',
                                                        style: TextStyle(fontSize: 11.5, color: p.tenue)),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );

                                    final controles = !editable
                                        ? const SizedBox.shrink()
                                        : Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              SizedBox(
                                                width: 116,
                                                child: TextField(
                                                  controller: _cantCtrl[key],
                                                  textAlign: TextAlign.right,
                                                  keyboardType: TextInputType.numberWithOptions(
                                                    decimal: true,
                                                    signed: _modo == 'agregar',
                                                  ),
                                                  onChanged: (_) => setState(() => _errorForm = null),
                                                  decoration: InputDecoration(
                                                    isDense: true,
                                                    labelText: _modo == 'agregar' ? 'Agregar (+/-)' : 'Nuevo stock',
                                                    hintText: _modo == 'agregar' ? '+0' : '0',
                                                    errorText: cantInvalida ? 'Inválido' : null,
                                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                                  ),
                                                ),
                                              ),
                                              if (nuevo != null && !cantInvalida && diff.abs() > 1e-6)
                                                Text(
                                                  _modo == 'agregar'
                                                      ? '→ ${_fmtCantidad(nuevo)}'
                                                      : '${diff > 0 ? '+' : ''}${_fmtCantidad(diff)}',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    fontFeatures: const [FontFeature.tabularFigures()],
                                                    color: nuevo < 0
                                                        ? p.rojoTexto
                                                        : diff > 0
                                                            ? p.verdeTexto
                                                            : p.ambarTexto,
                                                  ),
                                                ),
                                              SizedBox(
                                                width: 82,
                                                child: TextField(
                                                  controller: _minCtrl[key],
                                                  textAlign: TextAlign.right,
                                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                  onChanged: (_) => setState(() => _errorForm = null),
                                                  decoration: const InputDecoration(
                                                    isDense: true,
                                                    labelText: 'Mín.',
                                                    hintText: '0',
                                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          );

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: p.superficie,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: p.borde),
                                      ),
                                      child: LayoutBuilder(builder: (_, box) {
                                        if (!editable) return infoSuc;
                                        if (box.maxWidth >= 560) {
                                          return Row(
                                            children: [
                                              Expanded(child: infoSuc),
                                              const SizedBox(width: 12),
                                              controles,
                                            ],
                                          );
                                        }
                                        return Column(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            infoSuc,
                                            const SizedBox(height: 10),
                                            Align(alignment: Alignment.centerRight, child: controles),
                                          ],
                                        );
                                      }),
                                    );
                                  }),
                              ],
                            ),
                          );
                        }),
                      ],
                    if (widget.puedeAjustar && hayEditable) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.superficieAlt,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.borde),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _motivoCtrl,
                              maxLength: 300,
                              decoration: const InputDecoration(
                                isDense: true,
                                labelText: 'Motivo (opcional)',
                                hintText: 'Ej.: Reposición, conteo físico, inventario inicial…',
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => setState(() => _mostrarLote = !_mostrarLote),
                                icon: Icon(_mostrarLote ? Icons.expand_less : Icons.expand_more, size: 18),
                                label: const Text('¿Registrar lote y vencimiento?'),
                              ),
                            ),
                            if (_mostrarLote) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 220,
                                    child: TextField(
                                      controller: _loteCtrl,
                                      maxLength: 40,
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        labelText: 'Código de lote',
                                        hintText: 'Ej.: L-2026-01',
                                        counterText: '',
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _loteCtrl.text.trim().isEmpty
                                        ? null
                                        : () async {
                                            final hoy = DateTime.now();
                                            final d = await showDatePicker(
                                              context: context,
                                              initialDate: _loteVence ?? hoy.add(const Duration(days: 180)),
                                              firstDate: DateTime(hoy.year - 2),
                                              lastDate: DateTime(hoy.year + 10),
                                            );
                                            if (d != null && mounted) setState(() => _loteVence = d);
                                          },
                                    icon: const Icon(Icons.event_outlined, size: 17),
                                    label: Text(_loteVence == null ? 'Vencimiento (opcional)' : 'Vence: ${_fmtFechaIso(_loteVence!)}'),
                                  ),
                                  if (_loteVence != null)
                                    IconButton(
                                      tooltip: 'Quitar fecha',
                                      onPressed: () => setState(() => _loteVence = null),
                                      icon: const Icon(Icons.close, size: 18),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('Obligatorio solo para productos que controlan lotes.', style: TextStyle(fontSize: 11.5, color: p.tenue)),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (_errorForm != null) ...[
                      const SizedBox(height: 12),
                      BannerAviso(texto: _errorForm!, tono: TonoInsignia.rojo, icono: Icons.error_outline),
                    ],
                  ],
                ),
      acciones: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.pop(context, _algoGuardado),
          child: const Text('Cerrar'),
        ),
        if (widget.puedeAjustar && hayEditable)
          FilledButton(
            onPressed: (_enviando || !resumen.hayCambios) ? null : _guardar,
            child: Text(
              _enviando
                  ? 'Guardando…'
                  : resumen.totalSucursales > 1
                      ? 'Guardar en ${resumen.totalSucursales} sucursales'
                      : 'Guardar cambios',
            ),
          ),
      ],
    );
  }
}
