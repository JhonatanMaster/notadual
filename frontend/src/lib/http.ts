import { ambienteDaRota, type Ambiente } from '@/lib/ambiente'

/**
 * Header que leva ao backend o ambiente da rota. O backend confere se ele bate com o resto da
 * requisicao e recusa quando diverge (fase 4).
 */
export const HEADER_AMBIENTE = 'X-NotaDual-Ambiente'

export class ErroHttp extends Error {
  readonly status: number

  constructor(status: number) {
    super(`A API respondeu ${status}`)
    this.name = 'ErroHttp'
    this.status = status
  }
}

export interface OpcoesClienteHttp {
  /** Endereco base da API. Vazio usa a mesma origem do frontend. */
  baseUrl: string
  /** Caminho atual do navegador, de onde sai o ambiente. */
  caminhoAtual: () => string
  /** Permite trocar o fetch nos testes. */
  fetch?: typeof fetch
}

export type Requisitar = <T>(caminho: string, init?: RequestInit) => Promise<T>

export function criarClienteHttp({ baseUrl, caminhoAtual, fetch: fetchImpl = fetch }: OpcoesClienteHttp): Requisitar {
  return async function requisitar<T>(caminho: string, init: RequestInit = {}): Promise<T> {
    const ambiente: Ambiente = ambienteDaRota(caminhoAtual())
    const headers = new Headers(init.headers)
    headers.set(HEADER_AMBIENTE, ambiente)
    if (!headers.has('Accept')) {
      headers.set('Accept', 'application/json')
    }

    // O login da fase 4 usa token no header, entao cookie de outra origem nunca precisa ir junto
    const resposta = await fetchImpl(`${baseUrl}${caminho}`, { ...init, headers, credentials: 'omit' })
    if (!resposta.ok) {
      throw new ErroHttp(resposta.status)
    }
    // Resposta sem corpo nao e JSON valido, e o json() lancaria SyntaxError num sucesso legitimo
    if (resposta.status === 204 || resposta.headers.get('Content-Length') === '0') {
      return undefined as T
    }
    const texto = await resposta.text()
    if (texto.trim() === '') {
      return undefined as T
    }
    return JSON.parse(texto) as T
  }
}

/** Cliente padrao da aplicacao, com o ambiente tirado da barra de endereco. */
export const api = criarClienteHttp({
  baseUrl: import.meta.env.VITE_API_URL ?? '',
  caminhoAtual: () => window.location.pathname,
})
