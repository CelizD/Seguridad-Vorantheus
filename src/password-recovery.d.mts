export declare const isTokenHash: (value: unknown) => value is string;
type Result = Promise<{ error: unknown }>;
export declare function resetPassword(
  auth: {
    verifyOtp(input: { token_hash: string; type: "recovery" }): Result;
    updateUser(input: { password: string }): Result;
    signOut(input: { scope: "local" | "global" }): Result;
  },
  input: { tokenHash: string; password: string; confirmation: string },
): Promise<"link" | "weak" | "mismatch" | "rejected" | "updated">;
