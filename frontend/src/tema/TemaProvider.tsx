import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react'
import { ContextoTemaReact, type PreferenciaTema } from '@/tema/contexto'

const CHAVE_ARMAZENAMENTO = 'notadual-tema'
const CONSULTA_ESCURO = '(prefers-color-scheme: dark)'

function preferenciaSalva(): PreferenciaTema {
  try {
    const valor = window.localStorage.getItem(CHAVE_ARMAZENAMENTO)
    return valor === 'claro' || valor === 'escuro' ? valor : 'sistema'
  } catch {
    // Navegador com armazenamento bloqueado segue o sistema
    return 'sistema'
  }
}

function sistemaEscuro(): boolean {
  return typeof window.matchMedia === 'function' && window.matchMedia(CONSULTA_ESCURO).matches
}

/**
 * Segue o tema do sistema operacional por padrao e permite fixar claro ou escuro.
 * A escolha manual fica salva no navegador.
 */
export function TemaProvider({ children }: { children: ReactNode }) {
  const [preferencia, setPreferencia] = useState<PreferenciaTema>(preferenciaSalva)
  const [escuroDoSistema, setEscuroDoSistema] = useState<boolean>(sistemaEscuro)

  useEffect(() => {
    if (typeof window.matchMedia !== 'function') {
      return
    }
    const consulta = window.matchMedia(CONSULTA_ESCURO)
    const aoMudar = (evento: MediaQueryListEvent) => setEscuroDoSistema(evento.matches)
    consulta.addEventListener('change', aoMudar)
    return () => consulta.removeEventListener('change', aoMudar)
  }, [])

  const escuroAtivo = preferencia === 'escuro' || (preferencia === 'sistema' && escuroDoSistema)

  useEffect(() => {
    document.documentElement.classList.toggle('dark', escuroAtivo)
  }, [escuroAtivo])

  const definirPreferencia = useCallback((nova: PreferenciaTema) => {
    setPreferencia(nova)
    try {
      if (nova === 'sistema') {
        window.localStorage.removeItem(CHAVE_ARMAZENAMENTO)
      } else {
        window.localStorage.setItem(CHAVE_ARMAZENAMENTO, nova)
      }
    } catch {
      // Sem armazenamento a escolha vale so ate fechar a aba
    }
  }, [])

  const valor = useMemo(
    () => ({ preferencia, escuroAtivo, definirPreferencia }),
    [preferencia, escuroAtivo, definirPreferencia],
  )
  return <ContextoTemaReact.Provider value={valor}>{children}</ContextoTemaReact.Provider>
}
