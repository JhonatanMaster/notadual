package br.com.notadual.sefaz.arquitetura;

import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.junit.AnalyzeClasses;
import com.tngtech.archunit.junit.ArchTest;
import com.tngtech.archunit.lang.ArchRule;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;

/**
 * Garante que o sefaz-cliente nao usa o pacote de impressao da java-nfe.
 *
 * As dependencias desse pacote (Thymeleaf, OpenHTMLtoPDF, PDFBox e ZXing) foram excluidas no pom. Uma
 * chamada a ele compilaria e so quebraria em execucao, com NoClassDefFoundError. O DANFE e o DANFCe sao
 * feitos na fase 11 com impressao propria.
 */
@AnalyzeClasses(packages = "br.com.notadual.sefaz", importOptions = ImportOption.DoNotIncludeTests.class)
class ImpressaoJavaNfeForaDeUsoTest {

    @ArchTest
    static final ArchRule naoUsaImpressaoDaJavaNfe = noClasses()
            .should().dependOnClassesThat().resideInAnyPackage("br.com.swconsultoria.nfe.impressao..")
            .because("as dependencias da impressao da java-nfe foram excluidas do build");
}
