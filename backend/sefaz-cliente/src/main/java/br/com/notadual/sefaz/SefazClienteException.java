package br.com.notadual.sefaz;

/**
 * Falha ao carregar o certificado ou ao falar com a SEFAZ.
 * Converte as excecoes checadas da java-nfe para que elas nao vazem para os outros modulos.
 */
public class SefazClienteException extends RuntimeException {

    public SefazClienteException(String mensagem, Throwable causa) {
        super(mensagem, causa);
    }
}
