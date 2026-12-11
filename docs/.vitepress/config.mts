import { defineConfig } from 'vitepress'

export default defineConfig({
  title: 'Tabalt',
  // GitHub Pages project site: https://antoniovizuete.github.io/tabalt/
  base: '/tabalt/',
  head: [['link', { rel: 'icon', type: 'image/png', href: '/tabalt/logo.png' }]],
  themeConfig: {
    logo: '/logo.png',
    socialLinks: [{ icon: 'github', link: 'https://github.com/antoniovizuete/tabalt' }],
  },
  locales: {
    root: {
      label: 'English',
      lang: 'en',
      description: 'Windows-style Alt+Tab window switcher for macOS',
      themeConfig: {
        nav: [{ text: 'Guide', link: '/guide' }, { text: 'Changelog', link: '/changelog' }],
        sidebar: [{ text: 'Guide', items: [
          { text: 'Getting started', link: '/guide' },
          { text: 'Permissions', link: '/guide#permissions' },
          { text: 'Limitations', link: '/guide#limitations' },
        ] }],
      },
    },
    es: {
      label: 'Español',
      lang: 'es',
      description: 'Alt+Tab al estilo Windows para cambiar de ventana en macOS',
      themeConfig: {
        nav: [{ text: 'Guía', link: '/es/guide' }, { text: 'Novedades', link: '/es/changelog' }],
        sidebar: [{ text: 'Guía', items: [
          { text: 'Primeros pasos', link: '/es/guide' },
          { text: 'Permisos', link: '/es/guide#permisos' },
          { text: 'Limitaciones', link: '/es/guide#limitaciones' },
        ] }],
        outline: { label: 'En esta página' },
        docFooter: { prev: 'Anterior', next: 'Siguiente' },
        darkModeSwitchLabel: 'Apariencia',
        sidebarMenuLabel: 'Menú',
        returnToTopLabel: 'Volver arriba',
        langMenuLabel: 'Cambiar idioma',
      },
    },
  },
})
