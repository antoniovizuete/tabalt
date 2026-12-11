import { createMarkdownRenderer } from 'vitepress'

// Built from GitHub Releases at docs build time; the release workflow re-runs the docs deploy after each release.
export default {
  async load() {
    const headers: Record<string, string> = { Accept: 'application/vnd.github+json' }
    if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`
    const res = await fetch('https://api.github.com/repos/antoniovizuete/tabalt/releases?per_page=100', { headers })
    if (!res.ok) throw new Error(`GitHub releases: ${res.status} ${res.statusText}`)
    const md = await createMarkdownRenderer('', {}, '/tabalt/')
    return (await res.json()).map((r: any) => ({
      tag: r.tag_name as string,
      date: (r.published_at as string).slice(0, 10),
      url: r.html_url as string,
      html: md.render(r.body ?? ''),
    }))
  },
}
