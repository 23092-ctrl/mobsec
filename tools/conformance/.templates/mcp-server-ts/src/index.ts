import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";

const server = new McpServer({ name: "demo", version: "0.1.0" });

// A tool = a name, an input schema, a function. The agent decides when to call it.
server.tool(
  "word_count",
  "Counts the words and lines of a text",
  { text: z.string().describe("Text to analyze") },
  async ({ text }) => {
    const words = text.trim().split(/\s+/).filter(Boolean).length;
    const lines = text.split("\n").length;
    return { content: [{ type: "text", text: `${words} mots, ${lines} lignes` }] };
  },
);

await server.connect(new StdioServerTransport());
