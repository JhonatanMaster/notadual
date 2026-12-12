import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
// Fontes empacotadas pelo npm, sem CDN, para nao vazar visita a terceiros nem depender deles
import '@fontsource-variable/inter'
import '@fontsource-variable/jetbrains-mono'
import './index.css'
import App from './App.tsx'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>,
)
