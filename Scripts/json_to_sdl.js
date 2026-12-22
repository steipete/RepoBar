#!/usr/bin/env node
const fs = require('node:fs');
const { buildClientSchema, getIntrospectionQuery, printSchema } = require('graphql');

async function fetchSchema() {
  const token = process.env.GITHUB_TOKEN;
  if (!token) throw new Error('GITHUB_TOKEN required');
  const endpoint = process.env.GITHUB_GRAPHQL || 'https://api.github.com/graphql';
  const response = await fetch(endpoint, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json', 'User-Agent': 'RepoBar-Codegen' },
    body: JSON.stringify({ query: getIntrospectionQuery() }),
    redirect: 'error',
    signal: AbortSignal.timeout(60000),
  });
  if (!response.ok) throw new Error(`Schema request failed (HTTP ${response.status})`);
  const { data, errors } = await response.json();
  if (errors?.length || !data?.__schema) throw new Error('Incomplete GraphQL introspection response');
  return { data };
}

async function main() {
  const [jsonPath, outPath, mode] = process.argv.slice(2);
  if (!jsonPath || !outPath || (mode && mode !== '--fetch')) {
    throw new Error('usage: json_to_sdl.js <schema.json> <schema.graphqls> [--fetch]');
  }
  const raw = mode === '--fetch' ? await fetchSchema() : JSON.parse(fs.readFileSync(jsonPath, 'utf8'));
  const sdl = printSchema(buildClientSchema(raw.data));
  if (mode === '--fetch') fs.writeFileSync(jsonPath, JSON.stringify(raw));
  fs.writeFileSync(outPath, sdl);
  console.log('wrote', outPath);
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
