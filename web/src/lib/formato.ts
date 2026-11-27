// Formatos de Perú: soles, fechas en hora de Lima.
const ZONA = "America/Lima";

export function soles(valor?: string | number | null) {
  if (valor === undefined || valor === null || valor === "") return "—";
  const n = typeof valor === "number" ? valor : Number(valor);
  const texto = "S/ " + Math.abs(n).toLocaleString("es-PE", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  return n < 0 ? "−" + texto : texto;
}

export function cantidad(valor?: string | null) {
  if (valor === undefined || valor === null) return "—";
  return Number(valor).toLocaleString("es-PE", { maximumFractionDigits: 3 });
}

export function fechaHora(iso?: string | null) {
  if (!iso) return "—";
  return new Date(iso).toLocaleString("es-PE", {
    timeZone: ZONA,
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
}

export function fecha(iso?: string | null) {
  if (!iso) return "—";
  // Las fechas de negocio llegan como YYYY-MM-DD: se muestran sin convertir zona
  const [y, m, d] = iso.slice(0, 10).split("-");
  return `${d}/${m}/${y}`;
}

export function hoyLima() {
  return new Date().toLocaleDateString("en-CA", { timeZone: ZONA });
}

export function duracion(segundos: number) {
  const h = Math.floor(segundos / 3600);
  const m = Math.floor((segundos % 3600) / 60);
  return h > 0 ? `${h} h ${m} min` : `${m} min`;
}
