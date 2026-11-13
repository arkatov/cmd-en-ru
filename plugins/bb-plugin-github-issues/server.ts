import { defineRpcContract, type BbPluginApi } from "@get-bb/plugin-sdk";
import { z } from "zod";
import { repositorySchema, filterSchema, issueSchema, listIssues, getIssue, readGitHub } from "./github";

export const rpcContract = defineRpcContract({
  defaults: { input: z.null(), output: z.object({ repository: z.string() }) },
  list: {
    input: z.object({ repository: repositorySchema, state: filterSchema, page: z.number().int().min(1).max(1000) }).strict(),
    output: z.object({ issues: z.array(issueSchema), hasMore: z.boolean() }),
  },
  view: {
    input: z.object({ repository: repositorySchema, number: z.number().int().positive() }).strict(),
    output: issueSchema,
  },
});

export default function plugin(bb: BbPluginApi) {
  const settings = bb.settings.define({
    repository: { type: "string", label: "Репозиторий GitHub (owner/repo)", default: "", experimental_schema: z.union([z.literal(""), repositorySchema]) },
  });
  const lifecycle = new AbortController();
  bb.onDispose(() => lifecycle.abort());
  const read = (endpoint: string) => readGitHub(endpoint, lifecycle.signal);
  bb.rpc.register(rpcContract, {
    defaults: async () => ({ repository: (await settings.get()).repository }),
    list: ({ repository, state, page }) => listIssues(repository, state, page, read),
    view: ({ repository, number }) => getIssue(repository, number, read),
  });
  bb.cli.register({
    name: "github-issues", summary: "Просмотр GitHub Issues",
    commands: [
      { name: "list", summary: "Список задач", usage: "bb github-issues list owner/repo [open|closed|all]" },
      { name: "view", summary: "Просмотр задачи", usage: "bb github-issues view owner/repo number" },
    ],
    async run(argv) {
      try {
        const [command, repository, value] = argv;
        if (argv.length < 2 || argv.length > 3) throw new Error("Используйте: list owner/repo [open|closed|all] или view owner/repo number");
        if (command === "list") {
          const result = await listIssues(repository, filterSchema.parse(value ?? "open"), 1, read);
          return { exitCode: 0, stdout: JSON.stringify({ ...result, issues: result.issues.map(({ body, ...issue }) => issue) }) };
        }
        if (command === "view") {
          const issue = await getIssue(repository, Number(value), read);
          return { exitCode: 0, stdout: JSON.stringify(issue) };
        }
        throw new Error("Неизвестная команда. Используйте list или view.");
      } catch (error) {
        return { exitCode: 1, stderr: error instanceof Error ? error.message : "Ошибка GitHub" };
      }
    },
  });
}
