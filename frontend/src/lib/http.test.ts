import { describe, expect, it, vi } from 'vitest'
import { HEADER_AMBIENTE, ErroHttp, criarClienteHttp } from '@/lib/http'

function fetchFalso(status = 200, corpo: unknown = { ok: true }) {
  return vi.fn<typeof fetch>(async () => new Response(JSON.stringify(corpo), { status }))
}

describe('cliente HTTP', () => {
  it('envia o header de homologação quando a rota começa com /h', async () => {
    const fetchImpl = fetchFalso()
    const requisitar = criarClienteHttp({ baseUrl: 'https://api.exemplo.test', caminhoAtual: () => '/h/documentos', fetch: fetchImpl })

    await requisitar('/documentos')

    const [url, init] = fetchImpl.mock.calls[0]
    expect(url).toBe('https://api.exemplo.test/documentos')
    expect(new Headers(init?.headers).get(HEADER_AMBIENTE)).toBe('homologacao')
    expect(init?.credentials).toBe('omit')
  })

  it('envia o header de produção nas rotas normais', async () => {
    const fetchImpl = fetchFalso()
    const requisitar = criarClienteHttp({ baseUrl: '', caminhoAtual: () => '/documentos', fetch: fetchImpl })

    await requisitar('/status')

    expect(new Headers(fetchImpl.mock.calls[0][1]?.headers).get(HEADER_AMBIENTE)).toBe('producao')
  })

  it('o header do ambiente não pode ser sobrescrito pela chamada', async () => {
    const fetchImpl = fetchFalso()
    const requisitar = criarClienteHttp({ baseUrl: '', caminhoAtual: () => '/documentos', fetch: fetchImpl })

    await requisitar('/status', { headers: { [HEADER_AMBIENTE]: 'homologacao' } })

    expect(new Headers(fetchImpl.mock.calls[0][1]?.headers).get(HEADER_AMBIENTE)).toBe('producao')
  })

  it('resposta de erro vira ErroHttp com o status', async () => {
    const requisitar = criarClienteHttp({ baseUrl: '', caminhoAtual: () => '/', fetch: fetchFalso(409) })

    await expect(requisitar('/x')).rejects.toMatchObject({ name: 'ErroHttp', status: 409 })
    await expect(requisitar('/x')).rejects.toBeInstanceOf(ErroHttp)
  })

  it('resposta 204 devolve undefined sem ler o corpo', async () => {
    const fetchImpl = vi.fn<typeof fetch>(async () => new Response(null, { status: 204 }))
    const requisitar = criarClienteHttp({ baseUrl: '', caminhoAtual: () => '/', fetch: fetchImpl })

    await expect(requisitar('/x', { method: 'DELETE' })).resolves.toBeUndefined()
  })

  it('resposta 200 com Content-Length 0 devolve undefined', async () => {
    const fetchImpl = vi.fn<typeof fetch>(async () => new Response('', { status: 200, headers: { 'Content-Length': '0' } }))
    const requisitar = criarClienteHttp({ baseUrl: '', caminhoAtual: () => '/', fetch: fetchImpl })

    await expect(requisitar('/x')).resolves.toBeUndefined()
  })

  it('resposta 200 com corpo vazio ou só espaços não lança SyntaxError', async () => {
    const fetchImpl = vi.fn<typeof fetch>(async () => new Response('  ', { status: 200 }))
    const requisitar = criarClienteHttp({ baseUrl: '', caminhoAtual: () => '/', fetch: fetchImpl })

    await expect(requisitar('/x')).resolves.toBeUndefined()
  })

  it('resposta com JSON continua sendo lida', async () => {
    const requisitar = criarClienteHttp({ baseUrl: '', caminhoAtual: () => '/', fetch: fetchFalso(200, { cStat: '107' }) })

    await expect(requisitar('/x')).resolves.toEqual({ cStat: '107' })
  })
})
