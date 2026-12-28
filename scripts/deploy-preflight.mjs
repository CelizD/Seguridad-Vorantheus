import { deployErrors } from "../src/deploy-preflight.mjs";
const errors = deployErrors(process.env);
if (errors.length) {
  for (const error of errors) console.error("FAIL:", error);
  process.exitCode = 1;
} else {
  console.log("PASS: static deployment configuration. Remote project, credentials and deployment remain unverified.");
}
