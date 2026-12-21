import { stagingErrors } from "../src/staging-preflight.mjs";
const errors = stagingErrors(process.env);
if (errors.length) {
  for (const error of errors) console.error("FAIL:", error);
  process.exitCode = 1;
} else {
  console.log("PASS: static staging configuration. Remote project, credentials and deployment remain unverified.");
}
