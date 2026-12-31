namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.Document;
using Origo.Bifrost.Manufacturing;

/// <summary>Issue 27 test report: writes the language it runs in, and a text translated in the product, into its dataset.</summary>
report 97604 "Mfg Print Language Tst ori"
{
    Caption = 'Mfg Print Language Tst ori', Locked = true;
    UsageCategory = None;
    DefaultRenderingLayout = TestLayout;

    dataset
    {
        dataitem(ProductionOrder; "Production Order")
        {
            column(No_; "No.")
            {
            }
            column(LanguageId; GlobalLanguage())
            {
            }
            column(TranslatedText; PrintType.GetDescription())
            {
            }
        }
    }

    rendering
    {
        layout(TestLayout)
        {
            Type = RDLC;
            LayoutFile = 'layouts/MfgPrintLanguage.rdlc';
        }
    }

    var
        PrintType: Codeunit "Prod Order Print Impl ori";
}
