import { screen, waitFor } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { renderizarNaRota } from '@/test/renderizar'

describe('EnvProvider', () => {
  it('em /h aplica data-env homolog, prefixo no título e a faixa magenta', async () => {
    renderizarNaRota('/h/documentos/nfe')

    await screen.findByRole('heading', { name: 'NFe', level: 1 })
    expect(document.documentElement).toHaveAttribute('data-env', 'homolog')
    await waitFor(() => expect(document.title).toBe('[HOMOLOG] NFe · NotaDual'))
    expect(screen.getByRole('note', { name: 'Ambiente de homologação' })).toHaveTextContent('não têm valor fiscal')
  })

  it('na raiz de homologação também aplica os sinais', async () => {
    renderizarNaRota('/h')

    await screen.findByRole('heading', { name: 'Início', level: 1 })
    expect(document.documentElement).toHaveAttribute('data-env', 'homolog')
    await waitFor(() => expect(document.title).toBe('[HOMOLOG] Início · NotaDual'))
  })

  it('sem /h não aplica data-env, prefixo nem faixa', async () => {
    renderizarNaRota('/documentos/nfe')

    await screen.findByRole('heading', { name: 'NFe', level: 1 })
    expect(document.documentElement).not.toHaveAttribute('data-env')
    await waitFor(() => expect(document.title).toBe('NFe · NotaDual'))
    expect(screen.queryByRole('note', { name: 'Ambiente de homologação' })).not.toBeInTheDocument()
  })

  it('caminho que só começa com h não é homologação', async () => {
    renderizarNaRota('/historico')

    await screen.findByRole('heading', { name: 'Página não encontrada', level: 1 })
    expect(document.documentElement).not.toHaveAttribute('data-env')
  })

  it('links do menu mantêm o ambiente', async () => {
    renderizarNaRota('/h/emitir')

    const link = await screen.findByRole('link', { name: 'Produtos' })
    expect(link).toHaveAttribute('href', '/h/cadastros/produtos')
  })
})
