import { resolveAccountRole } from "./roles.ts";

Deno.test("ADMIN can assign each of the five official roles", () => {
  for (const role of ["ADMIN", "ASLAP", "KA_SPPG", "AG", "AK"]) {
    if (resolveAccountRole("ADMIN", role) !== role) throw new Error("ADMIN role assignment failed: " + role);
  }
});

Deno.test("KA_SPPG is always restricted to ASLAP", () => {
  for (const role of ["ASLAP", "ADMIN", "KA_SPPG", "AG", "AK"]) {
    if (resolveAccountRole("KA_SPPG", role) !== "ASLAP") throw new Error("KA_SPPG was not forced to ASLAP");
  }
});

Deno.test("operational roles cannot create accounts", () => {
  for (const caller of ["ASLAP", "AG", "AK", "UNKNOWN"]) {
    if (resolveAccountRole(caller, "ASLAP") !== null) throw new Error(caller + " must not create accounts");
  }
});

Deno.test("unknown roles are rejected", () => {
  if (resolveAccountRole("ADMIN", "OWNER") !== null) throw new Error("Unknown role was accepted");
  if (resolveAccountRole("KA_SPPG", "OWNER") !== null) throw new Error("Unknown role was accepted");
});
