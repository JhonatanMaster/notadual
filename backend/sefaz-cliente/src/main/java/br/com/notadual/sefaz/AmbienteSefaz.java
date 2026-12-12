package br.com.notadual.sefaz;

/**
 * Ambiente da SEFAZ em que o documento vale. O codigo e o tpAmb do leiaute.
 */
public enum AmbienteSefaz {

    PRODUCAO("1"),
    HOMOLOGACAO("2");

    private final String tpAmb;

    AmbienteSefaz(String tpAmb) {
        this.tpAmb = tpAmb;
    }

    public String tpAmb() {
        return tpAmb;
    }
}
