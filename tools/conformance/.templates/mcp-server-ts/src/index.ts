import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";

const server = new McpServer({ name: "demo", version: "0.1.0" });

// Un outil = un nom, un schéma d'entrée, une fonction. L'agent décide quand l'appeler.
server.tool(
  "word_count",
  "Compte les mots et les lignes d'un texte",
  { text: z.string().describe("Texte à analyser") },
  async ({ text }) => {
    const words = text.trim().split(/\s+/).filter(Boolean).length;
    const lines = text.split("\n").length;
    return { content: [{ type: "text", text: `${words} mots, ${lines} lignes` }] };
  },
);

await server.connect(new StdioServerTransport());
