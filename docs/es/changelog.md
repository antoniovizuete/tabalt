---
outline: false
---

<script setup>
import { data as releases } from '../changelog.data.ts'
</script>

# Novedades

Todas las versiones en [GitHub](https://github.com/antoniovizuete/tabalt/releases) (las notas están en inglés). Tabalt busca actualizaciones por su cuenta; también puedes usar **Check for Updates…** en el menú de la barra.

<div v-for="r in releases" :key="r.tag">
  <h2 :id="r.tag"><a :href="r.url">{{ r.tag }}</a> <Badge type="info" :text="r.date" /></h2>
  <div v-html="r.html" />
</div>
