export const BERKALA_ROLES = ["ADMIN", "ASLAP", "KA_SPPG", "AG", "AK"] as const;
export type BerkalaRole = typeof BERKALA_ROLES[number];

export function resolveAccountRole(callerRole: string, requestedRole: string): BerkalaRole | null {
  if (!BERKALA_ROLES.includes(requestedRole as BerkalaRole)) return null;
  if (callerRole === "ADMIN") return requestedRole as BerkalaRole;
  if (callerRole === "KA_SPPG") return "ASLAP";
  return null;
}
