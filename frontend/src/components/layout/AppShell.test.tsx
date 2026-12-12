import { screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it } from 'vitest'
import { renderizarNaRota } from '@/test/renderizar'

describe('AppShell', () => {
  it('tem skip link para o conteúdo principal', async () => {
    renderizarNaRota('/')

    const pular = await screen.findByRole('link', { name: 'Pular para o conteúdo' })
    expect(pular).toHaveAttribute('href', '#conteudo')
    expect(screen.getByRole('main')).toHaveAttribute('id', 'conteudo')
  })

  it('mostra a trilha da página atual', async () => {
    renderizarNaRota('/cadastros/naturezas-operacao')

    const trilha = await screen.findByRole('navigation', { name: 'Trilha de navegação' })
    expect(trilha).toHaveTextContent('Início')
    expect(trilha).toHaveTextContent('Cadastros')
    expect(screen.getByText('Naturezas de operação', { selector: '[aria-current="page"]' })).toBeInTheDocument()
  })

  it('recolhe o menu e mantém os nomes para leitor de tela', async () => {
    const usuario = userEvent.setup()
    renderizarNaRota('/')

    await usuario.click(await screen.findByRole('button', { name: 'Recolher menu' }))

    expect(screen.getByRole('button', { name: 'Expandir menu' })).toHaveAttribute('aria-expanded', 'false')
    expect(screen.getByRole('link', { name: 'Status SEFAZ' })).toBeInTheDocument()
  })

  it('Ctrl+K avisa pela região de notificações com aria-live', async () => {
    const usuario = userEvent.setup()
    renderizarNaRota('/')
    await screen.findByRole('heading', { name: 'Início', level: 1 })

    await usuario.keyboard('{Control>}k{/Control}')

    expect(await screen.findByText('A busca rápida chega numa próxima fase.')).toBeInTheDocument()
    const regiao = screen.getByRole('region', { name: /Notificações/ })
    expect(regiao).toHaveAttribute('aria-live', 'polite')
  })

  it('rota inexistente mostra a página 404 com link para o início do mesmo ambiente', async () => {
    renderizarNaRota('/h/nao-existe')

    await screen.findByRole('heading', { name: 'Página não encontrada', level: 1 })
    expect(screen.getByRole('link', { name: 'Ir para o início' })).toHaveAttribute('href', '/h')
  })
})
