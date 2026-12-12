package br.com.notadual.sefaz;

import br.com.swconsultoria.nfe.dom.enuns.AmbienteEnum;

/**
 * Lancada quando alguem tenta montar uma configuracao para um ambiente que ainda nao esta liberado.
 * Existe para que um engano de configuracao nunca vire nota com valor fiscal.
 */
public class AmbienteNaoPermitidoException extends IllegalStateException {

    private static final String MOTIVO = "Nesta fase o NotaDual so conversa com a SEFAZ de homologacao.";

    public AmbienteNaoPermitidoException(AmbienteSefaz ambiente) {
        super("Ambiente " + ambiente + " (tpAmb " + ambiente.tpAmb() + ") ainda nao e permitido. " + MOTIVO);
    }

    /** Usada pela trava que confere a configuracao da java-nfe logo antes da chamada de rede. */
    AmbienteNaoPermitidoException(AmbienteEnum ambiente) {
        super("Ambiente " + ambiente + " na configuracao da java-nfe ainda nao e permitido. " + MOTIVO);
    }
}
