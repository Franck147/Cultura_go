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

class KpiCultura extends StatelessWidget {
  const KpiCultura({super.key, required this.etiqueta, required this.valor, this.detalle, this.icono});
  final String etiqueta, valor;
  final String? detalle;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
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
          Text(
            valor,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: p.tinta,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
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
  const EstadoVacio({super.key, required this.texto, this.icono = Icons.inbox_outlined});
  final String texto;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 32, color: p.tenue),
            const SizedBox(height: 8),
            Text(texto, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.tenue)),
          ],
        ),
      ),
    );
  }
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
