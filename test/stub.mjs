// A stand-in for the Automatio API. The first word of the goal picks the behaviour.
import http from "node:http";
const jobs = new Map(); let posts = 0;
const send = (res, code, body) => { res.writeHead(code, { "content-type": "application/json" }); res.end(JSON.stringify(body)); };
http.createServer((req, res) => {
  let raw = ""; req.setEncoding("utf8"); req.on("data", (c) => (raw += c)); req.on("end", () => {
    if (req.url === "/log") return send(res, 200, { posts, jobs: [...jobs.values()] });
    if (req.headers.authorization !== "Bearer test-key") return send(res, 401, { error: "Invalid API key", code: "unauthorized" });
    if (req.method === "POST" && req.url === "/api/v1/agent") {
      const { goal, idempotencyKey } = JSON.parse(raw); posts++;
      let job = jobs.get(idempotencyKey);
      if (!job) { job = { jobId: `job-${jobs.size + 1}`, goal, idempotencyKey, reads: 0 }; jobs.set(idempotencyKey, job); if (goal.startsWith("FLAKY")) return send(res, 503, { error: "Try again" }); }
      return send(res, 202, { jobId: job.jobId, status: "running" });
    }
    const job = [...jobs.values()].find((j) => req.url === `/api/v1/agent/${j.jobId}`);
    if (!job) return send(res, 404, { error: "Job not found" });
    job.reads++;
    const word = job.goal.split(" ")[0];
    if (word === "SLOW" || job.reads < 2) return send(res, 200, { jobId: job.jobId, status: "running", result: null, creditsSpent: 0 });
    if (word === "FAIL") return send(res, 200, { jobId: job.jobId, status: "failed", result: null, creditsSpent: 3 });
    if (word === "ASK") return send(res, 200, { jobId: job.jobId, status: "awaiting_input", result: null, creditsSpent: 3 });
    send(res, 200, { jobId: job.jobId, status: "completed", result: `Done: ${job.goal}`, creditsSpent: 21 });
  });
}).listen(8099, "0.0.0.0", () => console.log("stub ready"));
