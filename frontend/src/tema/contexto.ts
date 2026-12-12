import { createContext, useContext } from 'react'

export type PreferenciaTema = 'sistema' | 'claro' | 'escuro'

export interface ContextoTema {
  preferencia: PreferenciaTema
  escuroAtivo: boolean
  definirPreferencia: (preferencia: PreferenciaTema) => void
}

export const ContextoTemaReact = createContext<ContextoTema | null>(null)

export function useTema(): ContextoTema {
  const contexto = useContext(ContextoTemaReact)
  if (!contexto) {
    throw new Error('useTema precisa estar dentro de TemaProvider')
  }
  return contexto
}
