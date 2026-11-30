import { NextResponse, type NextRequest } from "next/server";
import { origenBackend } from "@/lib/bff";

export async function GET(_req: NextRequest, context: { params: Promise<{ path: string[] }> }) {
  const { path } = await context.params;
  if (
    path.length === 0 ||
    path.some((seg) => !seg || seg === "." || seg === ".." || seg.includes("\\") || !/^[A-Za-z0-9._-]+$/.test(seg))
  ) {
    return new NextResponse(null, { status: 400 });
  }
  const destino = `${origenBackend()}/uploads/${path.map(encodeURIComponent).join("/")}`;
  try {
    const upstream = await fetch(destino, { cache: "no-store" });
    if (!upstream.ok) return new NextResponse(null, { status: upstream.status });
    const h = new Headers();
    const ct = upstream.headers.get("content-type");
    if (ct) h.set("content-type", ct);
    h.set("cache-control", "public, max-age=86400");
    return new NextResponse(await upstream.arrayBuffer(), { status: 200, headers: h });
  } catch {
    return new NextResponse(null, { status: 502 });
  }
}
