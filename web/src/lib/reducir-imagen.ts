/** Lado máximo con que se envía una foto: el servidor la deja en 500 px, así que 1000 px sobra. */
const LADO_MAXIMO = 1000;
/** Debajo de esto (y sin pasar el lado máximo) la imagen se envía tal cual. */
const PESO_LIBRE = 400 * 1024;

function aBlob(canvas: HTMLCanvasElement, tipo: string, calidad: number) {
  return new Promise<Blob | null>((ok) => canvas.toBlob(ok, tipo, calidad));
}

/**
 * Achica una foto en el navegador antes de subirla: una foto de cámara de
 * 5–12 MB queda en unos cientos de KB, así no choca con el límite de 5 MB del
 * servidor y gasta menos datos. Respeta la orientación de la cámara (EXIF) y
 * la transparencia de los PNG. Si algo falla, devuelve el archivo original.
 */
export async function reducirImagen(archivo: File): Promise<File> {
  if (!archivo.type.startsWith("image/") || archivo.type === "image/gif") return archivo;
  try {
    const bitmap = await createImageBitmap(archivo, { imageOrientation: "from-image" });
    const lado = Math.max(bitmap.width, bitmap.height);
    if (lado <= LADO_MAXIMO && archivo.size <= PESO_LIBRE) {
      bitmap.close();
      return archivo;
    }
    const escala = Math.min(1, LADO_MAXIMO / lado);
    const canvas = document.createElement("canvas");
    canvas.width = Math.round(bitmap.width * escala);
    canvas.height = Math.round(bitmap.height * escala);
    const ctx = canvas.getContext("2d");
    if (!ctx) return archivo;
    ctx.imageSmoothingQuality = "high";
    ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    bitmap.close();

    // WebP conserva la transparencia; si el navegador no lo genera, JPEG (o PNG para logos con fondo transparente)
    let blob = await aBlob(canvas, "image/webp", 0.82);
    if (!blob || blob.type !== "image/webp") blob = await aBlob(canvas, archivo.type === "image/png" ? "image/png" : "image/jpeg", 0.82);
    if (!blob || blob.size >= archivo.size) return archivo;
    const ext = blob.type.split("/")[1] === "jpeg" ? "jpg" : blob.type.split("/")[1];
    const nombre = `${archivo.name.replace(/\.[^.]+$/, "") || "foto"}.${ext}`;
    return new File([blob], nombre, { type: blob.type, lastModified: Date.now() });
  } catch {
    return archivo;
  }
}
