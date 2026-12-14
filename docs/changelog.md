---
outline: false
---

<script setup>
import { data as releases } from './changelog.data.ts'
</script>

# Changelog

Every release on [GitHub](https://github.com/antoniovizuete/tabalt/releases). Tabalt checks for updates on its own; you can also use **Check for Updates…** in the menu bar item.

<div v-for="r in releases" :key="r.tag">
  <h2 :id="r.tag"><a :href="r.url">{{ r.tag }}</a> <Badge type="info" :text="r.date" /></h2>
  <div v-html="r.html" />
</div>
