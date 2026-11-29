import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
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
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  late final Animation<double> _opacidad = Tween<double>(begin: 1, end: 0.45).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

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
    return SizedBox(
      height: 175,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in datos)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (d.valor > 0)
                      Text(
                        'S/${d.valor.toStringAsFixed(0)}',
                        style: TextStyle(fontSize: 10, color: p.tinta, fontFeatures: const [FontFeature.tabularFigures()]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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
              ),
            ),
        ],
      ),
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
