package br.com.notadual.sefaz;

import br.com.swconsultoria.nfe.schemas.TRetConsStatServ;

import java.time.Duration;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Servico de status com resposta fixa, para outros modulos testarem quem usa a consulta sem SEFAZ.
 * Publicado no test-jar do sefaz-cliente.
 */
public final class ServicoStatusSefazDeTeste {

    private ServicoStatusSefazDeTeste() {
    }

    public static ServicoStatusSefaz comResposta(ConfiguracaoSefazFactory fabrica, CertificadoA1 certificado,
                                                 String cStat, String xMotivo, Duration latencia) {
        AtomicLong relogio = new AtomicLong();
        return new ServicoStatusSefaz(fabrica, certificado, configuracao -> {
            TRetConsStatServ retorno = new TRetConsStatServ();
            retorno.setTpAmb(AmbienteSefaz.HOMOLOGACAO.tpAmb());
            retorno.setCStat(cStat);
            retorno.setXMotivo(xMotivo);
            return retorno;
        }, () -> relogio.getAndAdd(latencia.toNanos()));
    }
}
