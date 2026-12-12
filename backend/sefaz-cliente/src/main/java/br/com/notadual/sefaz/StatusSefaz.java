package br.com.notadual.sefaz;

import java.time.Duration;

/**
 * Resultado da consulta de status do servico da SEFAZ.
 *
 * @param uf UF consultada
 * @param ambiente ambiente consultado
 * @param cStat codigo de situacao devolvido pela SEFAZ
 * @param xMotivo descricao devolvida pela SEFAZ
 * @param tempoResposta tempo entre o envio e o retorno, medido no NotaDual
 */
public record StatusSefaz(String uf, AmbienteSefaz ambiente, String cStat, String xMotivo, Duration tempoResposta) {

    /** cStat 107 e o unico que significa servico em operacao. */
    public static final String CSTAT_EM_OPERACAO = "107";

    public boolean emOperacao() {
        return CSTAT_EM_OPERACAO.equals(cStat);
    }
}
