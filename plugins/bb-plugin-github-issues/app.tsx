import { useEffect, useState, type FormEvent } from "react";
import { definePluginApp, useRpc, UrlLink } from "@get-bb/plugin-sdk/app";
import type { rpcContract } from "./server";
import type { Issue } from "./github";
import { issueStatus } from "./status";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";

function Status({ issue }: { issue: Issue }) {
  return <span className={`inline-flex rounded-full border px-2 py-0.5 text-xs ${issue.state === "open" ? "text-green-600 dark:text-green-400" : "text-purple-600 dark:text-purple-400"}`}>{issueStatus(issue)}</span>;
}
function message(error: unknown) { return error instanceof Error ? error.message : "Не удалось загрузить задачи"; }
function IssueDetails({ repository, number, refresh }: { repository: string; number: number; refresh: number }) {
  const rpc = useRpc<typeof rpcContract>();
  const [issue, setIssue] = useState<Issue | null>(null);
  const [error, setError] = useState("");
  useEffect(() => {
    let active = true;
    setIssue(null); setError("");
    rpc.call("view", { repository, number }).then(value => { if (active) setIssue(value); }, error => { if (active) setError(message(error)); });
    return () => { active = false; };
  }, [rpc, repository, number, refresh]);
  if (error) return <p role="alert" className="text-destructive">{error}</p>;
  if (!issue) return <p role="status">Загрузка задачи…</p>;
  const url = `https://github.com/${repository}/issues/${issue.number}`;
  return <article className="min-w-0 space-y-4" aria-label={`Задача #${number}`}>
    <div className="flex flex-wrap items-center gap-2"><Status issue={issue} /><span className="text-sm text-muted-foreground">#{issue.number}</span></div>
    <h2 className="break-words text-xl font-semibold">{issue.title}</h2>
    <p className="text-sm text-muted-foreground">Автор: {issue.user?.login ?? "—"} · Обновлена: {new Date(issue.updated_at).toLocaleString("ru-RU")} · Комментарии: {issue.comments}</p>
    <dl className="space-y-2 text-sm">
      <div><dt className="text-muted-foreground">Исполнители</dt><dd>{issue.assignees.map(person => person.login).join(", ") || "Не назначены"}</dd></div>
      <div><dt className="text-muted-foreground">Метки</dt><dd>{issue.labels.map(label => label.name).join(", ") || "Нет"}</dd></div>
      {issue.milestone && <div><dt className="text-muted-foreground">Milestone</dt><dd>{issue.milestone.title}</dd></div>}
    </dl>
    <UrlLink href={url} className="inline-block text-sm text-primary underline">Открыть в GitHub ↗</UrlLink>
    <div className="whitespace-pre-wrap break-words border-t border-border pt-4 text-sm leading-relaxed">{issue.body || "Описание отсутствует."}</div>
  </article>;
}
function IssuesPage() {
  const rpc = useRpc<typeof rpcContract>();
  const [input, setInput] = useState("");
  const [repository, setRepository] = useState("");
  const [state, setState] = useState<"open" | "closed" | "all">("open");
  const [page, setPage] = useState(1);
  const [refresh, setRefresh] = useState(0);
  const [search, setSearch] = useState("");
  const [issues, setIssues] = useState<Issue[]>([]);
  const [hasMore, setHasMore] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [selected, setSelected] = useState<number | null>(null);
  useEffect(() => {
    let active = true;
    rpc.call("defaults").then(({ repository }) => { if (active && repository) { setInput(repository); setRepository(repository); } }, error => { if (active) setError(message(error)); });
    return () => { active = false; };
  }, [rpc]);
  useEffect(() => {
    if (!repository) return;
    let active = true;
    setLoading(true); setError(""); setIssues([]); setHasMore(false); setSelected(null);
    rpc.call("list", { repository, state, page }).then(result => {
      if (active) { setIssues(result.issues); setHasMore(result.hasMore); setLoading(false); }
    }, error => { if (active) { setError(message(error)); setLoading(false); } });
    return () => { active = false; };
  }, [rpc, repository, state, page, refresh]);
  function submit(event: FormEvent) {
    event.preventDefault();
    const value = input.trim();
    if (!/^[a-zA-Z0-9][a-zA-Z0-9-]*\/[a-zA-Z0-9_.-]+$/.test(value)) { setError("Укажите репозиторий в формате owner/repo"); return; }
    setRepository(value); setPage(1); setSearch(""); setRefresh(value => value + 1);
  }
  const visible = issues.filter(issue => `#${issue.number} ${issue.title} ${issue.labels.map(label => label.name).join(" ")} ${issue.assignees.map(person => person.login).join(" ")}`.toLowerCase().includes(search.toLowerCase()));
  return <div className="h-full min-h-0 overflow-y-auto">
    <div className="mx-auto max-w-6xl space-y-5 p-4 md:p-6">
      <header><h1 className="text-2xl font-semibold">GitHub Issues</h1><p className="mt-1 text-sm text-muted-foreground">Задачи репозитория, их статусы и описание.</p></header>
      <form onSubmit={submit} className="flex flex-wrap gap-2">
        <Input aria-label="Репозиторий GitHub" placeholder="owner/repo" value={input} onChange={event => setInput(event.target.value)} className="min-w-40 flex-1" />
        <Button type="submit" disabled={!input.trim()}>Показать задачи</Button>
      </form>
      <div className="flex flex-wrap items-center gap-3">
        <label className="flex items-center gap-2 text-sm">Статус
          <select value={state} onChange={event => { setState(event.target.value as typeof state); setPage(1); }} className="rounded-md border border-input bg-background px-3 py-2">
            <option value="open">Открытые</option><option value="closed">Закрытые</option><option value="all">Все</option>
          </select>
        </label>
        <Input aria-label="Поиск на текущей странице" placeholder="Поиск на этой странице…" value={search} onChange={event => setSearch(event.target.value)} className="min-w-40 flex-1" />
        <Button variant="outline" disabled={!repository || loading} onClick={() => setRefresh(value => value + 1)}>Обновить</Button>
      </div>
      {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
      {!repository && <p className="rounded-lg border border-dashed border-border p-6 text-sm text-muted-foreground">Введите owner/repo. Для приватных репозиториев используйте gh auth login на сервере BB. Репозиторий по умолчанию можно указать в Settings → Plugins → GitHub Issues.</p>}
      {repository && <div className="grid items-start gap-5 lg:grid-cols-2">
        <section aria-label="Список задач" aria-busy={loading}>
          <div className="overflow-hidden rounded-lg border border-border">
            {loading ? <p role="status" className="p-5 text-sm">Загрузка задач…</p> : visible.length === 0 ? <p role="status" className="p-5 text-sm text-muted-foreground">{search ? "Нет совпадений на этой странице." : "На этой странице задач нет."}</p> :
              <ul className="divide-y divide-border">{visible.map(issue => <li key={issue.number}>
                <button type="button" onClick={() => setSelected(issue.number)} aria-pressed={selected === issue.number} className={`w-full space-y-2 p-4 text-left hover:bg-muted focus-visible:outline focus-visible:outline-2 focus-visible:outline-ring ${selected === issue.number ? "bg-muted" : ""}`}>
                  <span className="block break-words text-sm font-medium"><span className="text-muted-foreground">#{issue.number}</span> {issue.title}</span>
                  <span className="flex flex-wrap items-center gap-2"><Status issue={issue} /><span className="text-xs text-muted-foreground">{issue.labels.map(label => label.name).join(" · ")}</span></span>
                </button>
              </li>)}</ul>}
          </div>
          <nav aria-label="Страницы задач" className="mt-3 flex items-center justify-between gap-2">
            <Button variant="outline" disabled={loading || page === 1} onClick={() => setPage(value => value - 1)}>Назад</Button>
            <span className="text-xs text-muted-foreground">Страница {page} · {visible.length} задач</span>
            <Button variant="outline" disabled={loading || !hasMore || page >= 1000} onClick={() => setPage(value => value + 1)}>Далее</Button>
          </nav>
        </section>
        <aside className="min-w-0 rounded-lg border border-border p-5">
          {selected !== null ? <IssueDetails key={`${repository}/${selected}`} repository={repository} number={selected} refresh={refresh} /> : <p className="text-sm text-muted-foreground">Выберите задачу для просмотра.</p>}
        </aside>
      </div>}
    </div>
  </div>;
}
export default definePluginApp(app => {
  app.slots.navPanel({ id: "issues", title: "GitHub Issues", icon: "ListTodo", path: "issues", component: IssuesPage });
});
