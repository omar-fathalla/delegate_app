/**
 * TAS-1187: the map picture of a branch for the photo stamp (pure part).
 */
import {readPosition} from "./attendance_verify_logic";

export const MAP_WIDTH = 480;
export const MAP_HEIGHT = 500;
export const MAP_ZOOM = 16;
/** Centres sit on a grid of about 50 m, so close branches share a picture. */
const GRID_PER_DEGREE = 2000;
const MAX_BYTES = 2 * 1024 * 1024;

export interface MapSpot {
  latitude: number;
  longitude: number;
  /** Where the picture is kept in Storage (clients cannot read it). */
  path: string;
}

function str(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

/** The two document ids asked for, or null when one is missing or a path. */
export function parseStampMapRequest(data: unknown): {organizationId: string; branchId: string} | null {
  const d = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const organizationId = str(d.organizationId);
  const branchId = str(d.branchId);
  const ok = (id: string) => id !== "" && id.length <= 200 && !id.includes("/") && id !== "." && id !== "..";
  return ok(organizationId) && ok(branchId) ? {organizationId, branchId} : null;
}

/** The map centre of a branch document; null when it has no position. */
export function mapSpotOf(branch: Record<string, unknown> | null | undefined): MapSpot | null {
  const at = readPosition(branch?.location);
  if (!at) return null;
  const round = (v: number) => Math.round(v * GRID_PER_DEGREE) / GRID_PER_DEGREE;
  const latitude = round(at.lat);
  const longitude = round(at.lng);
  const name = `z${MAP_ZOOM}_${latitude.toFixed(4)}_${longitude.toFixed(4)}`;
  return {latitude, longitude, path: `branch_stamp_maps/${name}.png`};
}

export function geoapifyUrl(spot: MapSpot, key: string): string {
  const q = new URLSearchParams({
    style: "osm-carto",
    width: String(MAP_WIDTH),
    height: String(MAP_HEIGHT),
    center: `lonlat:${spot.longitude},${spot.latitude}`,
    zoom: String(MAP_ZOOM),
    lang: "ar",
    format: "png",
    apiKey: key,
  });
  return `https://maps.geoapify.com/v1/staticmap?${q}`;
}

/** Only a PNG of the asked size is kept, never an error page. */
export function isMapPicture(b: Buffer): boolean {
  return b.length > 24 && b.length <= MAX_BYTES &&
    b.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])) &&
    b.readUInt32BE(16) === MAP_WIDTH && b.readUInt32BE(20) === MAP_HEIGHT;
}
