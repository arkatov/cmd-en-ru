import type { Issue } from "./github";

export function issueStatus(issue: Pick<Issue, "state" | "state_reason">): string {
  if (issue.state === "open") return "Открыта";
  return issue.state_reason === "not_planned" ? "Закрыта без выполнения" :
    issue.state_reason === "completed" ? "Завершена" : "Закрыта";
}
