namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Foundation.Reporting;
using Microsoft.Inventory.Item;
using Microsoft.Manufacturing.Document;
using Origo.Bifrost;
using Origo.Bifrost.Manufacturing;
using System.Environment.Configuration;
using System.Globalization;
using System.Reflection;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>Issue 27: Manufacturing.ProductionOrder.Print through the public dispatcher, on orders the test creates itself.</summary>
codeunit 97699 "Mfg Print Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        TempSavedSelections: Record "Report Selections" temporary;
        Data: Codeunit "Mfg Test Data ori";
        Fixture: Codeunit "Mfg Print Fixture ori";
        Capture: Codeunit "Mfg Print Capture ori";
        Assert: Codeunit "Library Assert";
        Prefix: Code[10];
        TestLanguageTok: Label 'X27IS', Locked = true;

    /// <summary>AC1, AC2: every document is a PDF, and its dataset holds order A but not order B, which needs the same item.</summary>
    [Test]
    procedure I27_AC1_AC2_EveryDocumentPrintsOnlyItsOrder()
    var
        Response: JsonObject;
        DocumentName: Text;
        LanguageId: Integer;
    begin
        Start();
        foreach LanguageId in Languages() do
            foreach DocumentName in Documents() do begin
                Response := Print(Request('A', DocumentName), LanguageId);
                AssertPdf(Response, DocumentName, 'A');
                Assert.AreEqual('Released', Data.TextValue(Response, 'orderStatus'), DocumentName);
                Assert.IsTrue(Capture.GetDataset().Contains(OrderNo('A')), DocumentName + ' must show the order: ' + Capture.GetDataset());
                Assert.IsFalse(Capture.GetDataset().Contains(OrderNo('B')), DocumentName + ' must not show another order: ' + Capture.GetDataset());
            end;
        Finish();
    end;

    /// <summary>AC1: the same order is found by number, by SystemId, by both, and in any case; blank and null count as not sent.</summary>
    [Test]
    procedure I27_AC1_IdentifiersAndCase()
    var
        Order: Record "Production Order";
        Body: JsonObject;
        Empty: JsonValue;
    begin
        Start();
        Order.Get(Order.Status::Released, OrderNo('A'));
        Body.Add('systemId', Format(Order.SystemId, 0, 4));
        Body.Add('document', 'JOBCARD');
        Body.Add('no', '');
        Body.Add('status', ' ');
        Body.Add('output', '');
        Empty.SetValueToNull();
        Body.Add('languageCode', Empty);
        AssertPdf(Print(Body, 1033), 'jobCard', 'A');
        Body.Replace('no', LowerCase(OrderNo('A')));
        Body.Replace('status', 'RELEASED');
        Body.Replace('output', 'Inline');
        AssertPdf(Print(Body, 1033), 'jobCard', 'A');
        Finish();
    end;

    /// <summary>Clarification 4: both spellings of Firm Planned are accepted and the answer always says FirmPlanned.</summary>
    [Test]
    procedure I27_StatusChoosesTheOrder()
    var
        Response: JsonObject;
        StatusText: Text;
        Spellings: List of [Text];
    begin
        Start();
        Spellings.AddRange('FirmPlanned', 'Firm Planned', 'firm planned', 'FIRMPLANNED');
        foreach StatusText in Spellings do begin
            Response := Print(WithKey(Request('M', 'jobCard'), 'status', StatusText), 1033);
            AssertPdf(Response, 'jobCard', 'M');
            Assert.AreEqual('FirmPlanned', Data.TextValue(Response, 'orderStatus'), StatusText);
        end;
        Response := Print(WithKey(Request('M', 'jobCard'), 'status', 'finished'), 1033);
        AssertPdf(Response, 'jobCard', 'M');
        Assert.AreEqual('Finished', Data.TextValue(Response, 'orderStatus'), 'A finished order can be printed.');
        Finish();
    end;

    /// <summary>AC3: the shortage list has an Excel layout by default. It is printed with the Word layout and no layout selection changes.</summary>
    [Test]
    procedure I27_AC3_ShortageListUsesWordAndKeepsLayoutSelection()
    var
        DesignTimeSelection: Codeunit "Design-time Report Selection";
        Before: Text;
    begin
        Start();
        UseReport("Report Selection Usage"::M3, 99000788, '');
        RemoveLayoutSelection(99000788);
        Before := LayoutSelections();
        AssertPdf(Print(Request('A', 'shortageList'), 1033), 'shortageList', 'A');
        Assert.IsTrue(Capture.GetPayload().Contains('.docx') or Capture.GetPayload().Contains('Word'), 'The Word layout is used: ' + Capture.GetPayload());
        Assert.AreEqual(Before, LayoutSelections(), 'The layout selection is unchanged.');
        Assert.AreEqual('', DesignTimeSelection.GetSelectedLayout(), 'The temporary layout is cleared after a print.');
        Refused(Request('D', 'shortageList'), 1033, 'PreconditionFailed');
        Assert.AreEqual(Before, LayoutSelections(), 'The layout selection is unchanged after a refusal.');
        Assert.AreEqual('', DesignTimeSelection.GetSelectedLayout(), 'The temporary layout is cleared after a refusal.');
        Finish();
    end;

    /// <summary>Clarification 6: an Excel layout on the selection line gives way to Word; an Excel layout the company chose does too, and stays chosen.</summary>
    [Test]
    procedure I27_LayoutOnLineAndCompanyLayout()
    var
        TenantSelection: Record "Tenant Report Layout Selection";
        ReportLayoutList: Record "Report Layout List";
        Before: Text;
    begin
        Start();
        RemoveLayoutSelection(99000788);
        UseReport("Report Selection Usage"::M3, 99000788, 'Excel');
        AssertPdf(Print(Request('A', 'shortageList'), 1033), 'shortageList', 'A');
        UseReport("Report Selection Usage"::M3, 99000788, 'Word');
        AssertPdf(Print(Request('A', 'shortageList'), 1033), 'shortageList', 'A');
        UseReport("Report Selection Usage"::M3, 99000788, '');
        ReportLayoutList.SetRange("Report ID", 99000788);
        ReportLayoutList.SetRange("Layout Format", ReportLayoutList."Layout Format"::Excel);
        ReportLayoutList.FindFirst();
        TenantSelection."Report ID" := 99000788;
        TenantSelection."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(TenantSelection."Company Name"));
        TenantSelection."Layout Name" := ReportLayoutList.Name;
        TenantSelection."App ID" := ReportLayoutList."Application ID";
        TenantSelection.Insert(false);
        Before := LayoutSelections();
        AssertPdf(Print(Request('A', 'shortageList'), 1033), 'shortageList', 'A');
        Assert.AreEqual(Before, LayoutSelections(), 'The company still has its Excel layout.');
        TenantSelection.Delete(false);
        Finish();
    end;

    /// <summary>AC4: the report on the first selection line is used for the three documents that have a selection; the picking list always uses its own.</summary>
    [Test]
    procedure I27_AC4_ChosenReportIsUsed()
    var
        Response: JsonObject;
    begin
        Start();
        UseReport("Report Selection Usage"::M1, 97600, '');
        UseReport("Report Selection Usage"::M2, 97600, '');
        UseReport("Report Selection Usage"::M3, 97600, '');
        AddSelection("Report Selection Usage"::M1, '9', 99000762, '');
        AddSelection("Report Selection Usage"::M1, '0', 0, '');
        Response := Print(Request('A', 'jobCard'), 1033);
        AssertPdf(Response, 'jobCard', 'A');
        Assert.AreEqual(97600, Data.NumberValue(Response, 'reportId'), 'Job card');
        Response := Print(Request('A', 'materialRequisition'), 1033);
        Assert.AreEqual(97600, Data.NumberValue(Response, 'reportId'), 'Material requisition');
        Response := Print(Request('A', 'shortageList'), 1033);
        Assert.AreEqual(97600, Data.NumberValue(Response, 'reportId'), 'Shortage list');
        Assert.IsFalse(Capture.GetDataset().Contains(OrderNo('B')), 'A chosen report gets the order filter too.');
        Response := Print(Request('A', 'pickingList'), 1033);
        Assert.AreEqual(99000766, Data.NumberValue(Response, 'reportId'), 'Picking list');
        Finish();
    end;

    /// <summary>AC5: the staged file and the inline base64 hold every byte of the PDF of their own call.</summary>
    [Test]
    procedure I27_AC5_StagedAndInlineHoldThePdf()
    var
        BlobStaging: Codeunit "Blob Staging ori";
        StagedPdf: Codeunit "Temp Blob";
        Response: JsonObject;
        StagingId: Guid;
        ContentType: Text;
        FileName: Text;
    begin
        Start();
        Response := Print(WithKey(Request('A', 'jobCard'), 'output', 'Staged'), 1033);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), Format(Response));
        Assert.IsFalse(Response.Contains('contentBase64'), 'A staged answer has no contentBase64.');
        Assert.AreEqual('true', LowerCase(Format(IsTrue(Response, 'staged'), 0, 9)), 'staged');
        Evaluate(StagingId, Data.TextValue(Response, 'stagingId'));
        Assert.IsTrue(BlobStaging.Take(StagingId, StagedPdf, ContentType, FileName), 'The staged file exists.');
        Assert.AreEqual(Capture.PdfBase64(), Capture.ToBase64(StagedPdf), 'The staged file is the PDF.');
        Assert.IsTrue(Capture.ToBase64(StagedPdf).StartsWith('JVBER'), 'The file starts with %PDF.');
        Assert.AreEqual(StagedPdf.Length(), Data.NumberValue(Response, 'byteSize'), 'byteSize');
        Assert.AreEqual(StagedPdf.Length(), Data.NumberValue(Response, 'sizeBytes'), 'sizeBytes');
        Assert.AreEqual('application/pdf', ContentType, 'Stored content type');
        Assert.AreEqual('application/pdf', Data.TextValue(Response, 'contentType'), 'contentType');
        Assert.AreEqual('jobCard-' + OrderNo('A') + '.pdf', FileName, 'Stored file name');

        Response := Print(Request('A', 'jobCard'), 1033);
        Assert.AreEqual(Capture.PdfBase64(), Data.TextValue(Response, 'contentBase64'), 'The inline answer is the PDF.');
        Assert.AreEqual(Capture.PdfLength(), Data.NumberValue(Response, 'sizeBytes'), 'sizeBytes');
        Assert.IsFalse(Response.Contains('stagingId') or Response.Contains('staged') or Response.Contains('byteSize'), 'An inline answer has no staged keys.');
        Finish();
    end;

    /// <summary>AC6: each parameter refusal has its code and changes nothing.</summary>
    [Test]
    procedure I27_AC6_ParameterRefusals()
    var
        Body: JsonObject;
        Empty: JsonValue;
        LanguageId: Integer;
    begin
        Start();
        Empty.SetValueToNull();
        foreach LanguageId in Languages() do begin
            Clear(Body);
            Body.Add('no', OrderNo('A'));
            Refused(Body, LanguageId, 'MissingParameter');
            Refused(WithKey(Body, 'document', ' '), LanguageId, 'MissingParameter');
            Refused(WithNull(Body, 'document'), LanguageId, 'MissingParameter');
            Clear(Body);
            Body.Add('document', 'jobCard');
            Refused(Body, LanguageId, 'MissingParameter');
            Refused(Request('A', 'ganttChart'), LanguageId, 'InvalidParameter');
            Refused(WithKey(Request('A', 'jobCard'), 'status', 'Open'), LanguageId, 'InvalidParameter');
            Refused(WithKey(Request('A', 'jobCard'), 'languageCode', 'X27NONE'), LanguageId, 'InvalidParameter');
            Refused(WithKey(Request('A', 'jobCard'), 'languageCode', 'X27NONEXISTING'), LanguageId, 'InvalidParameter');
            Refused(WithKey(Request('A', 'jobCard'), 'output', 'printer'), LanguageId, 'InvalidParameter');
            Refused(WithKey(Request('A', 'jobCard'), 'no', 'X27456789012345678901'), LanguageId, 'InvalidParameter');
            Refused(WithNumber(Request('A', 'jobCard'), 'document'), LanguageId, 'InvalidParameterFormat');
            Refused(WithNumber(Request('A', 'jobCard'), 'output'), LanguageId, 'InvalidParameterFormat');
            Refused(WithNumber(Request('A', 'jobCard'), 'no'), LanguageId, 'InvalidParameterFormat');
            Refused(WithKey(Request('A', 'jobCard'), 'systemId', 'not-a-guid'), LanguageId, 'InvalidParameterFormat');
            Refused(WithKey(Request('A', 'jobCard'), 'printer', 'X'), LanguageId, 'UnknownParameter');
            Refused(WithKey(WithKey(Request('A', 'ganttChart'), 'output', 'printer'), 'extra', 'X'), LanguageId, 'MultipleErrors');
        end;
        Finish();
    end;

    /// <summary>AC6: a missing, ambiguous or contradictory order is refused; the ambiguous refusal lists the statuses.</summary>
    [Test]
    procedure I27_AC6_OrderRefusals()
    var
        Order: Record "Production Order";
        Response: JsonObject;
        Body: JsonObject;
        LanguageId: Integer;
    begin
        Start();
        Order.Get(Order.Status::Released, OrderNo('A'));
        foreach LanguageId in Languages() do begin
            Refused(Request('NONE', 'jobCard'), LanguageId, 'RecordNotFound');
            Refused(WithKey(Request('A', 'jobCard'), 'status', 'Planned'), LanguageId, 'RecordNotFound');
            Clear(Body);
            Body.Add('systemId', Format(CreateGuid(), 0, 4));
            Body.Add('document', 'jobCard');
            Refused(Body, LanguageId, 'RecordNotFound');
            Refused(WithKey(Request('B', 'jobCard'), 'systemId', Format(Order.SystemId, 0, 4)), LanguageId, 'ConflictingIdentifiers');
            Refused(WithKey(WithKey(Request('A', 'jobCard'), 'systemId', Format(Order.SystemId, 0, 4)), 'status', 'Finished'), LanguageId, 'ConflictingIdentifiers');
            Response := Refused(Request('M', 'jobCard'), LanguageId, 'AmbiguousRecord');
            Assert.IsTrue(Data.TextValue(Response, 'error').Contains('FirmPlanned, Finished'), Data.TextValue(Response, 'error'));
        end;
        Finish();
    end;

    /// <summary>AC6, clarification 2: an order with nothing to print is refused for each document, never answered with an empty PDF.</summary>
    [Test]
    procedure I27_AC6_NothingToPrint()
    var
        LanguageId: Integer;
    begin
        Start();
        foreach LanguageId in Languages() do begin
            Refused(Request('C', 'jobCard'), LanguageId, 'PreconditionFailed');
            Refused(Request('C', 'materialRequisition'), LanguageId, 'PreconditionFailed');
            Refused(Request('D', 'shortageList'), LanguageId, 'PreconditionFailed');
            Refused(Request('C', 'pickingList'), LanguageId, 'PreconditionFailed');
            Refused(WithKey(Request('M', 'pickingList'), 'status', 'Finished'), LanguageId, 'PreconditionFailed');
        end;
        // D differs from C only in its component and routing, so the same order prints the other documents.
        AssertPdf(Print(Request('D', 'materialRequisition'), 1033), 'materialRequisition', 'D');
        AssertPdf(Print(Request('D', 'pickingList'), 1033), 'pickingList', 'D');
        Fixture.ReserveFromSameOrder(Prefix, 'D');
        Refused(Request('D', 'materialRequisition'), 1033, 'PreconditionFailed');
        Finish();
    end;

    /// <summary>AC6: no report, a report without an order, without a PDF layout, with no rows, that fails or that asks a question.</summary>
    [Test]
    procedure I27_AC6_ReportRefusals()
    var
        Response: JsonObject;
        LanguageId: Integer;
    begin
        Start();
        foreach LanguageId in Languages() do begin
            RemoveSelections("Report Selection Usage"::M1);
            Refused(Request('A', 'jobCard'), LanguageId, 'PreconditionFailed');
            UseReport("Report Selection Usage"::M1, 97603, '');
            Refused(Request('A', 'jobCard'), LanguageId, 'PreconditionFailed');
            Assert.AreEqual('', Capture.GetDataset(), 'A report without a production order is refused before it runs.');
            UseReport("Report Selection Usage"::M1, 99000766, '');
            Refused(Request('A', 'jobCard'), LanguageId, 'PreconditionFailed');
            UseReport("Report Selection Usage"::M1, 97602, '');
            Refused(Request('A', 'jobCard'), LanguageId, 'PreconditionFailed');
            UseReport("Report Selection Usage"::M1, 97606, '');
            Refused(Request('A', 'jobCard'), LanguageId, 'PreconditionFailed');
            UseReport("Report Selection Usage"::M1, 97605, '');
            Refused(Request('A', 'jobCard'), LanguageId, 'PreconditionFailed');
            UseReport("Report Selection Usage"::M1, 97601, '');
            Response := Refused(Request('A', 'jobCard'), LanguageId, 'PreconditionFailed');
            Assert.IsTrue(Data.TextValue(Response, 'error').Contains('X27-RENDER-FAILED'), 'The refusal carries the text of the report: ' + Data.TextValue(Response, 'error'));
            Assert.AreEqual(OrderNo('A'), OrderDescription('A'), 'Nothing a failing report committed is kept.');
        end;
        Finish();
    end;

    /// <summary>AC7: a report that changes the order and commits is printed, and the change is gone.</summary>
    [Test]
    procedure I27_AC7_CommittedChangeIsRolledBack()
    var
        Before: Text;
    begin
        Start();
        UseReport("Report Selection Usage"::M1, 97600, '');
        Before := Snapshot();
        AssertPdf(Print(Request('A', 'jobCard'), 1033), 'jobCard', 'A');
        Assert.AreEqual(OrderNo('A'), OrderDescription('A'), 'The description is as before.');
        Assert.AreEqual(Before, Snapshot(), 'No record was added or removed.');
        Finish();
    end;

    /// <summary>AC8: languageCode sets the language of the document only, also when the print is refused; without it the call's language is used.</summary>
    [Test]
    procedure I27_AC8_DocumentLanguage()
    var
        Language: Record Language;
        PrintType: Codeunit "Prod Order Print Impl ori";
        SessionLanguage: Integer;
        IcelandicText: Text;
    begin
        Start();
        Language.Code := TestLanguageTok;
        Language.Name := TestLanguageTok;
        Language."Windows Language ID" := 1039;
        Language.Insert(false);
        SessionLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        IcelandicText := PrintType.GetDescription();
        GlobalLanguage(1033);
        Assert.AreNotEqual(IcelandicText, PrintType.GetDescription(), 'The product text is translated.');
        UseReport("Report Selection Usage"::M1, 97604, '');
        AssertPdf(Print(WithKey(Request('A', 'jobCard'), 'languageCode', LowerCase(TestLanguageTok)), 1033), 'jobCard', 'A');
        Assert.IsTrue(Capture.GetDataset().Contains('>1039<'), 'The report runs in the requested language: ' + Capture.GetDataset());
        Assert.IsTrue(Capture.GetDataset().Contains(IcelandicText), 'The text is Icelandic: ' + Capture.GetDataset());
        Assert.AreEqual(1033, GlobalLanguage(), 'The session language is back after a print.');
        AssertPdf(Print(Request('A', 'jobCard'), 1033), 'jobCard', 'A');
        Assert.IsTrue(Capture.GetDataset().Contains('>1033<'), 'Without languageCode the language of the call is used.');
        AssertPdf(Print(Request('A', 'jobCard'), 1039), 'jobCard', 'A');
        Assert.IsTrue(Capture.GetDataset().Contains('>1039<'), 'Without languageCode the language of the call is used.');
        UseReport("Report Selection Usage"::M1, 97601, '');
        Refused(WithKey(Request('A', 'jobCard'), 'languageCode', TestLanguageTok), 1033, 'PreconditionFailed');
        Assert.AreEqual(1033, GlobalLanguage(), 'The session language is back after a refusal.');
        GlobalLanguage(SessionLanguage);
        Language.Delete(false);
        Finish();
    end;

    /// <summary>AC9: every help chapter is there in English, the catalogue texts and refusals are translated, and releasing an order points here.</summary>
    [Test]
    procedure I27_AC9_HelpAndTexts()
    var
        PrintType: Codeunit "Prod Order Print Impl ori";
        EnglishHelp: Text;
        EnglishDescription: Text;
        EnglishKeywords: Text;
        EnglishSelection: Text;
        English: JsonObject;
        Icelandic: JsonObject;
        Chapter: Text;
        Expected: Text;
        SessionLanguage: Integer;
    begin
        Start();
        EnglishHelp := Help('Manufacturing.ProductionOrder.Print', 1033);
        foreach Chapter in 'envelope|target|parameters|response|errors|effect|related|workflow|examples|overview|notes'.Split('|') do
            Assert.IsTrue(EnglishHelp.Contains('"' + Chapter + '"'), 'Missing chapter ' + Chapter);
        foreach Expected in 'jobCard|materialRequisition|shortageList|pickingList|languageCode|AmbiguousRecord|ConflictingIdentifiers|stagingId|Manufacturing.ProductionOrder.ChangeStatus|"effect":"read"'.Split('|') do
            Assert.IsTrue(EnglishHelp.Contains(Expected), 'Help must name ' + Expected);
        Assert.IsTrue(Help('Manufacturing.ProductionOrder.Print', 1039).Contains('Print one shop-floor document of a production order as PDF'), 'Help stays English.');
        Assert.IsTrue(Help('Manufacturing.ProductionOrder.ChangeStatus', 1033).Contains('Manufacturing.ProductionOrder.Print'), 'Releasing an order points to the print.');

        SessionLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        EnglishDescription := PrintType.GetDescription();
        EnglishKeywords := PrintType.GetKeywords();
        EnglishSelection := PrintType.GetSelectionDescription();
        GlobalLanguage(1039);
        Assert.IsTrue(PrintType.GetDescription().Contains('framleiðslupöntunar'), PrintType.GetDescription());
        Assert.IsTrue(PrintType.GetKeywords().Contains('verkspjald'), PrintType.GetKeywords());
        Assert.IsTrue(PrintType.GetSelectionDescription().Contains('Eingöngu lestur'), PrintType.GetSelectionDescription());
        GlobalLanguage(SessionLanguage);
        Assert.IsTrue(EnglishDescription.StartsWith('Prints the job card') and EnglishKeywords.Contains('job card') and EnglishSelection.StartsWith('Read-only'), 'English catalogue texts');

        English := Refused(Request('C', 'jobCard'), 1033, 'PreconditionFailed');
        Icelandic := Refused(Request('C', 'jobCard'), 1039, 'PreconditionFailed');
        Assert.AreEqual('Production order ' + OrderNo('C') + ' has no routing lines, so there is no job card to print.', Data.TextValue(English, 'error'), 'English refusal');
        Assert.AreEqual('Framleiðslupöntun ' + OrderNo('C') + ' hefur engar leiðarlínur og því er ekkert verkspjald til að prenta.', Data.TextValue(Icelandic, 'error'), 'Icelandic refusal');
        Assert.AreEqual('Add routing lines to the production order in Business Central, or print another document.', Data.TextValue(English, 'nextStep'), 'English next step');
        Assert.AreEqual('Bættu leiðarlínum við framleiðslupöntunina í Business Central, eða prentaðu annað skjal.', Data.TextValue(Icelandic, 'nextStep'), 'Icelandic next step');
        Finish();
    end;

    local procedure Start()
    begin
        Prefix := CopyStr('X27' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 10);
        Fixture.Seed(Prefix);
        SaveSelections();
        UseReport("Report Selection Usage"::M1, 99000762, '');
        UseReport("Report Selection Usage"::M2, 99000765, '');
        UseReport("Report Selection Usage"::M3, 99000788, '');
        Clear(Capture);
        BindSubscription(Capture);
    end;

    local procedure Finish()
    begin
        UnbindSubscription(Capture);
        RestoreSelections();
        Fixture.Cleanup(Prefix);
        Commit();
    end;

    local procedure Print(Body: JsonObject; LanguageId: Integer): JsonObject
    begin
        Capture.Reset();
        Commit();
        exit(Data.Invoke("Message Type ori"::"Manufacturing.ProductionOrder.Print", Body, LanguageId, false));
    end;

    local procedure Refused(Body: JsonObject; LanguageId: Integer; ExpectedCode: Text) Response: JsonObject
    var
        Before: Text;
    begin
        Before := Snapshot();
        Response := Print(Body, LanguageId);
        Data.AssertRefusal(Response, ExpectedCode);
        Assert.IsFalse(Response.Contains('contentBase64') or Response.Contains('stagingId'), 'A refusal carries no PDF.');
        Assert.AreEqual(Before, Snapshot(), ExpectedCode + ' must not change the number of records.');
    end;

    local procedure AssertPdf(Response: JsonObject; DocumentName: Text; OrderName: Text)
    var
        Raw: Text;
    begin
        Response.WriteTo(Raw);
        Assert.AreEqual('Success', Data.TextValue(Response, 'status'), CopyStr(Raw, 1, 1000));
        Assert.AreEqual(DocumentName, Data.TextValue(Response, 'document'), 'document');
        Assert.AreEqual(OrderNo(OrderName), Data.TextValue(Response, 'documentNo'), 'documentNo');
        Assert.AreEqual(DocumentName + '-' + OrderNo(OrderName) + '.pdf', Data.TextValue(Response, 'fileName'), 'fileName');
        Assert.AreEqual('application/pdf', Data.TextValue(Response, 'mimeType'), 'mimeType');
        Assert.AreNotEqual('', Data.TextValue(Response, 'reportName'), 'reportName');
        Assert.IsTrue(Data.TextValue(Response, 'contentBase64').StartsWith('JVBER'), 'The content starts with %PDF.');
        Assert.IsTrue(Data.NumberValue(Response, 'sizeBytes') > 500, 'The PDF is not empty.');
    end;

    local procedure Snapshot(): Text
    var
        Order: Record "Production Order";
        OrderLine: Record "Prod. Order Line";
        Component: Record "Prod. Order Component";
        RoutingLine: Record "Prod. Order Routing Line";
        Item: Record Item;
        Selections: Record "Report Selections";
        StagedFiles: RecordRef;
    begin
        // The staging table of Foundation is internal; only its number of rows is read.
        StagedFiles.Open(10078382);
        exit(StrSubstNo('%1|%2|%3|%4|%5|%6|%7|%8', Order.Count(), OrderLine.Count(), Component.Count(), RoutingLine.Count(), Item.Count(), Selections.Count(), StagedFiles.Count(), LayoutSelections()));
    end;

    local procedure LayoutSelections(): Text
    var
        TenantSelection: Record "Tenant Report Layout Selection";
        ReportLayoutSelection: Record "Report Layout Selection";
        Rows: TextBuilder;
    begin
        if TenantSelection.FindSet() then
            repeat
                Rows.Append(Format(TenantSelection) + ';');
            until TenantSelection.Next() = 0;
        if ReportLayoutSelection.FindSet() then
            repeat
                Rows.Append(Format(ReportLayoutSelection) + ';');
            until ReportLayoutSelection.Next() = 0;
        exit(Rows.ToText());
    end;

    /// <summary>The test company may have its own layout for the report; the test needs the layout the report comes with. Test isolation restores the rows.</summary>
    local procedure RemoveLayoutSelection(ReportId: Integer)
    var
        TenantSelection: Record "Tenant Report Layout Selection";
        ReportLayoutSelection: Record "Report Layout Selection";
    begin
        TenantSelection.SetRange("Report ID", ReportId);
        TenantSelection.DeleteAll(false);
        ReportLayoutSelection.SetRange("Report ID", ReportId);
        ReportLayoutSelection.DeleteAll(false);
    end;

    local procedure SaveSelections()
    var
        Selections: Record "Report Selections";
    begin
        TempSavedSelections.Reset();
        TempSavedSelections.DeleteAll(false);
        FilterSelections(Selections);
        if Selections.FindSet() then
            repeat
                TempSavedSelections := Selections;
                TempSavedSelections.Insert(false);
            until Selections.Next() = 0;
    end;

    local procedure RestoreSelections()
    var
        Selections: Record "Report Selections";
    begin
        FilterSelections(Selections);
        Selections.DeleteAll(false);
        if TempSavedSelections.FindSet() then
            repeat
                Selections := TempSavedSelections;
                Selections.Insert(false);
            until TempSavedSelections.Next() = 0;
    end;

    local procedure FilterSelections(var Selections: Record "Report Selections")
    begin
        Selections.SetFilter(Usage, '%1|%2|%3', Selections.Usage::M1, Selections.Usage::M2, Selections.Usage::M3);
    end;

    local procedure RemoveSelections(Usage: Enum "Report Selection Usage")
    var
        Selections: Record "Report Selections";
    begin
        Selections.SetRange(Usage, Usage);
        Selections.DeleteAll(false);
    end;

    local procedure UseReport(Usage: Enum "Report Selection Usage"; ReportId: Integer; LayoutName: Text[250])
    begin
        RemoveSelections(Usage);
        AddSelection(Usage, '1', ReportId, LayoutName);
    end;

    local procedure AddSelection(Usage: Enum "Report Selection Usage"; Sequence: Code[10]; ReportId: Integer; LayoutName: Text[250])
    var
        Selections: Record "Report Selections";
    begin
        Selections.Init();
        Selections.Usage := Usage;
        Selections.Sequence := Sequence;
        Selections."Report ID" := ReportId;
        Selections."Report Layout Name" := LayoutName;
        Selections.Insert(false);
    end;

    local procedure OrderDescription(Name: Text): Text
    var
        Order: Record "Production Order";
    begin
        Order.Get(Order.Status::Released, OrderNo(Name));
        exit(Order.Description);
    end;

    local procedure OrderNo(Name: Text): Code[20]
    begin
        exit(Fixture.OrderNo(Prefix, Name));
    end;

    local procedure Request(OrderName: Text; DocumentName: Text) Body: JsonObject
    begin
        Body.Add('no', OrderNo(OrderName));
        Body.Add('document', DocumentName);
    end;

    local procedure WithKey(Source: JsonObject; KeyName: Text; Value: Text) Body: JsonObject
    begin
        Body := Source.Clone().AsObject();
        if Body.Contains(KeyName) then
            Body.Replace(KeyName, Value)
        else
            Body.Add(KeyName, Value);
    end;

    local procedure WithNumber(Source: JsonObject; KeyName: Text) Body: JsonObject
    begin
        Body := Source.Clone().AsObject();
        if Body.Contains(KeyName) then
            Body.Remove(KeyName);
        Body.Add(KeyName, 27);
    end;

    local procedure WithNull(Source: JsonObject; KeyName: Text) Body: JsonObject
    var
        Empty: JsonValue;
    begin
        Empty.SetValueToNull();
        Body := Source.Clone().AsObject();
        Body.Add(KeyName, Empty);
    end;

    local procedure IsTrue(Response: JsonObject; KeyName: Text): Boolean
    var
        Token: JsonToken;
    begin
        Response.Get(KeyName, Token);
        exit(Token.AsValue().AsBoolean());
    end;

    local procedure Help(MessageTypeName: Text; LanguageId: Integer) Raw: Text
    var
        Body: JsonObject;
        Names: JsonArray;
    begin
        Names.Add(MessageTypeName);
        Body.Add('messageTypes', Names);
        Data.Invoke("Message Type ori"::"Help.Implementation.Get", Body, LanguageId, false).WriteTo(Raw);
    end;

    local procedure Documents(): List of [Text]
    begin
        exit('jobCard|materialRequisition|shortageList|pickingList'.Split('|'));
    end;

    local procedure Languages() Result: List of [Integer]
    begin
        Result.Add(1033);
        Result.Add(1039);
    end;
}
