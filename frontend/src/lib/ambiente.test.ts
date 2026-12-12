import { describe, expect, it } from 'vitest'
import { ambienteDaRota, caminhoNoAmbiente, caminhoSemAmbiente } from '@/lib/ambiente'

describe('ambiente pela rota', () => {
  it.each([
    ['/', 'producao'],
    ['/documentos/nfe', 'producao'],
    ['/historico', 'producao'],
    ['/h', 'homologacao'],
    ['/h/', 'homologacao'],
    ['/h/documentos/nfe', 'homologacao'],
  ])('%s é %s', (caminho, esperado) => {
    expect(ambienteDaRota(caminho)).toBe(esperado)
  })

  it('tira e põe o prefixo de homologação', () => {
    expect(caminhoSemAmbiente('/h/documentos/nfe')).toBe('/documentos/nfe')
    expect(caminhoSemAmbiente('/h')).toBe('/')
    expect(caminhoSemAmbiente('/eventos')).toBe('/eventos')
    expect(caminhoNoAmbiente('homologacao', '/eventos')).toBe('/h/eventos')
    expect(caminhoNoAmbiente('homologacao', '/')).toBe('/h')
    expect(caminhoNoAmbiente('producao', 'eventos')).toBe('/eventos')
  })
})
