import { screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it } from 'vitest'
import { renderizarNaRota } from '@/test/renderizar'

describe('ChaveAmbiente', () => {
  it('ir para homologação exige confirmação e cancelar mantém a rota', async () => {
    const usuario = userEvent.setup()
    const { roteador } = renderizarNaRota('/documentos/nfe?pagina=2')
    const grupo = await screen.findByRole('group', { name: 'Ambiente' })

    await usuario.click(within(grupo).getByRole('button', { name: 'Homologação' }))

    const dialogo = await screen.findByRole('dialog', { name: 'Entrar no ambiente de homologação?' })
    expect(roteador.state.location.pathname).toBe('/documentos/nfe')

    await usuario.click(within(dialogo).getByRole('button', { name: 'Cancelar' }))
    await waitFor(() => expect(screen.queryByRole('dialog')).not.toBeInTheDocument())
    expect(roteador.state.location.pathname).toBe('/documentos/nfe')
    expect(document.documentElement).not.toHaveAttribute('data-env')
  })

  it('confirmar leva para a mesma tela em /h mantendo a busca', async () => {
    const usuario = userEvent.setup()
    const { roteador } = renderizarNaRota('/documentos/nfe?pagina=2')
    const grupo = await screen.findByRole('group', { name: 'Ambiente' })

    await usuario.click(within(grupo).getByRole('button', { name: 'Homologação' }))
    const dialogo = await screen.findByRole('dialog')
    await usuario.click(within(dialogo).getByRole('button', { name: 'Ir para homologação' }))

    await waitFor(() => expect(roteador.state.location.pathname).toBe('/h/documentos/nfe'))
    expect(roteador.state.location.search).toBe('?pagina=2')
    expect(document.documentElement).toHaveAttribute('data-env', 'homolog')
  })

  it('voltar para produção também pede confirmação', async () => {
    const usuario = userEvent.setup()
    const { roteador } = renderizarNaRota('/h/eventos')
    const grupo = await screen.findByRole('group', { name: 'Ambiente' })

    expect(within(grupo).getByRole('button', { name: 'Homologação' })).toHaveAttribute('aria-pressed', 'true')
    await usuario.click(within(grupo).getByRole('button', { name: 'Produção' }))

    const dialogo = await screen.findByRole('dialog', { name: 'Voltar para produção?' })
    expect(roteador.state.location.pathname).toBe('/h/eventos')

    await usuario.click(within(dialogo).getByRole('button', { name: 'Voltar para produção' }))
    await waitFor(() => expect(roteador.state.location.pathname).toBe('/eventos'))
    expect(document.documentElement).not.toHaveAttribute('data-env')
  })

  it('clicar no ambiente atual não abre o modal', async () => {
    const usuario = userEvent.setup()
    renderizarNaRota('/eventos')
    const grupo = await screen.findByRole('group', { name: 'Ambiente' })

    await usuario.click(within(grupo).getByRole('button', { name: 'Produção' }))

    expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
  })
})
