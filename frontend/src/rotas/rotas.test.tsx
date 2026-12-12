import { screen } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { renderizarNaRota } from '@/test/renderizar'

describe('rotas por ambiente', () => {
  it('/H/eventos não entra na árvore de homologação e cai como página inexistente de produção', async () => {
    renderizarNaRota('/H/eventos')

    await screen.findByRole('heading', { name: 'Página não encontrada', level: 1 })
    expect(screen.queryByTestId('faixa-homologacao')).not.toBeInTheDocument()
    expect(screen.getByRole('link', { name: 'Ir para o início' })).toHaveAttribute('href', '/')
  })

  it('/h/eventos continua abrindo eventos em homologação', async () => {
    renderizarNaRota('/h/eventos')

    await screen.findByRole('heading', { name: 'Eventos', level: 1 })
    expect(screen.getByTestId('faixa-homologacao')).toBeInTheDocument()
  })
})
