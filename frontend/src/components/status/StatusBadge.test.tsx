import { render, screen } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { StatusBadge } from '@/components/status/StatusBadge'
import { LISTA_STATUS, STATUS_DOCUMENTO } from '@/components/status/status-documento'

describe('StatusBadge', () => {
  it('cobre os sete status de documento', () => {
    expect(LISTA_STATUS).toEqual(['autorizada', 'rejeitada', 'pendente', 'incerta', 'cancelada', 'denegada', 'rascunho'])
  })

  it.each(LISTA_STATUS)('mostra rótulo e ícone para %s', (status) => {
    const { container } = render(<StatusBadge status={status} />)

    const selo = screen.getByText(STATUS_DOCUMENTO[status].rotulo)
    expect(selo).toBeVisible()
    expect(selo).toHaveAttribute('data-status', status)

    // O icone acompanha o texto e fica escondido do leitor de tela para o rotulo nao ser lido duas vezes
    const icone = container.querySelector('svg')
    expect(icone).not.toBeNull()
    expect(icone).toHaveAttribute('aria-hidden', 'true')
  })

  it('usa ícones diferentes para status diferentes', () => {
    const icones = new Set(LISTA_STATUS.map((status) => STATUS_DOCUMENTO[status].Icone))
    expect(icones.size).toBe(LISTA_STATUS.length)
  })
})
