namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Manufacturing.ProductionBOM;
using Origo.Bifrost;
using Origo.Bifrost.Manufacturing;
using System.TestLibraries.Utilities;

/// <summary>
/// Native tests for Manufacturing.ProductionBOM.SetStatus.
/// AC13, the refresh loop, stays out of this suite until Manufacturing.ProductionOrder.Refresh exists.
/// A skipped test would fail the full-suite rule, so that acceptance stays dependent rather than skipped.
/// </summary>
codeunit 97660 "Prod BOM Status Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "BOM Routing Test Lib ori";
        Context: Codeunit "BOM Routing Context ori";

    [Test]
    procedure AC01_CertifyNewBom_ReturnsPreviousStatusAndHeaderFacts()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        ComponentNo: Code[20];
        ParentItemNo: Code[20];
        Response: JsonObject;
    begin
        // [GIVEN] A new production BOM with one component item, used by a different item.
        // The component must not point back at this BOM, or the standard circular check refuses certification.
        Lib.Sweep();
        BomNo := Lib.NewNo();
        ComponentNo := Lib.NewNo();
        ParentItemNo := Lib.NewNo();
        Lib.CreateItem(ComponentNo, '', '');
        Lib.CreateItem(ParentItemNo, BomNo, '');
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);
        Lib.CreateBomLine(BomNo, '', 10000, Enum::"Production BOM Line Type"::Item, ComponentNo);

        // [WHEN] The BOM is certified
        Response := Lib.SetBomStatus(BomNo, '', 'Certified', false);

        // [THEN] The header is certified and the answer names the previous status, the low-level code and the item count
        Lib.AssertSuccess(Response);
        Assert.AreEqual('New', Lib.GetText(Response, 'previousStatus'), 'previousStatus');
        Assert.AreEqual('Certified', Lib.GetText(Response, 'recordStatus'), 'recordStatus');
        Assert.AreEqual('', Lib.GetText(Response, 'versionCode'), 'versionCode');
        Assert.IsTrue(Lib.GetBoolean(Response, 'changed'), 'changed');
        Assert.AreEqual(1, Lib.GetInteger(Response, 'usedOnItems'), 'usedOnItems');
        Assert.IsTrue(Lib.HasProperty(Response, 'lowLevelCode'), 'lowLevelCode');
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::Certified, Header.Status, 'header status');
        Assert.IsFalse(Context.IsActive(), 'context must be clear after success');
        Lib.Sweep();
    end;

    [Test]
    procedure AC01_CertifyUnderDevelopmentBom_Succeeds()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        ItemNo: Code[20];
        Response: JsonObject;
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        ItemNo := Lib.NewNo();
        Lib.CreateItem(ItemNo, '', '');
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::"Under Development", true);
        Lib.CreateBomLine(BomNo, '', 10000, Enum::"Production BOM Line Type"::Item, ItemNo);

        Response := Lib.SetBomStatus(BomNo, '', 'certified', false);

        Lib.AssertSuccess(Response);
        Assert.AreEqual('UnderDevelopment', Lib.GetText(Response, 'previousStatus'), 'previousStatus');
        Assert.AreEqual('Certified', Lib.GetText(Response, 'recordStatus'), 'recordStatus');
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::Certified, Header.Status, 'header status');
        Lib.Sweep();
    end;

    [Test]
    procedure AC02_UnderDevelopment_MakesTheLineWritableAgain()
    var
        Header: Record "Production BOM Header";
        Line: Record "Production BOM Line";
        BomNo: Code[20];
        ItemNo: Code[20];
        Response: JsonObject;
    begin
        // [GIVEN] A certified production BOM
        Lib.Sweep();
        BomNo := Lib.NewNo();
        ItemNo := Lib.NewNo();
        Lib.CreateItem(ItemNo, '', '');
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::"Under Development", true);
        Lib.CreateBomLine(BomNo, '', 10000, Enum::"Production BOM Line Type"::Item, ItemNo);
        Lib.AssertSuccess(Lib.SetBomStatus(BomNo, '', 'Certified', false));
        Line.Get(BomNo, '', 10000);

        // [WHEN] A line is edited while the BOM is certified, then the BOM is returned to Under Development and the line is edited again
        Response := Lib.SetField('Production BOM Line', Line.SystemId, 'Description', 'blocked edit');
        Lib.AssertRefusal(Response, 'BusinessCentralError', Header.FieldCaption(Status));
        Lib.AssertSuccess(Lib.SetBomStatus(BomNo, '', 'UnderDevelopment', false));
        Line.Get(BomNo, '', 10000);
        Response := Lib.SetField('Production BOM Line', Line.SystemId, 'Description', 'open edit');

        // [THEN] The second edit is stored
        Lib.AssertSuccess(Response);
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::"Under Development", Header.Status, 'header status');
        Line.Get(BomNo, '', 10000);
        Assert.AreEqual('open edit', Line.Description, 'line description');
        Lib.Sweep();
    end;

    [Test]
    procedure AC03_CircularReference_IsBusinessCentralError()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        Response: JsonObject;
        PreviousDynamicLowLevelCode: Boolean;
    begin
        // The circular walk runs only when Dynamic Low-Level Code is off. Restore the company value before the assertions.
        Lib.Sweep();
        PreviousDynamicLowLevelCode := Lib.SetDynamicLowLevelCode(false);
        BomNo := Lib.NewNo();
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);
        Lib.CreateBomLine(BomNo, '', 10000, Enum::"Production BOM Line Type"::"Production BOM", BomNo);

        Response := Lib.SetBomStatus(BomNo, '', 'Certified', false);
        Lib.SetDynamicLowLevelCode(PreviousDynamicLowLevelCode);

        Lib.AssertRefusal(Response, 'BusinessCentralError', Lib.ExpectedText('circular', 'hringvísun'));
        Assert.IsTrue(ResponseTextContains(Response, 'Data.Records.Set'), 'nextStep names Data.Records.Set');
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::New, Header.Status, 'status unchanged');
        Assert.IsFalse(Context.IsActive(), 'context must be clear after the error');
        Lib.Sweep();
    end;

    [Test]
    procedure AC03_MissingUnitOfMeasure_IsBusinessCentralError()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        ItemNo: Code[20];
        Response: JsonObject;
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        ItemNo := Lib.NewNo();
        Lib.CreateItem(ItemNo, '', '');
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, false);
        Lib.CreateBomLine(BomNo, '', 10000, Enum::"Production BOM Line Type"::Item, ItemNo);

        Response := Lib.SetBomStatus(BomNo, '', 'Certified', false);

        Lib.AssertRefusal(Response, 'BusinessCentralError', Header.FieldCaption("Unit of Measure Code"));
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::New, Header.Status, 'status unchanged');
        Lib.Sweep();
    end;

    [Test]
    procedure AC03_EmptyComponent_IsBusinessCentralError()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        Response: JsonObject;
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);
        Lib.CreateBomLine(BomNo, '', 10000, Enum::"Production BOM Line Type"::Item, '');

        Response := Lib.SetBomStatus(BomNo, '', 'Certified', false);

        Lib.AssertRefusal(Response, 'BusinessCentralError', Lib.ExpectedText('No.', 'Nr.'));
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::New, Header.Status, 'status unchanged');
        Lib.Sweep();
    end;

    [Test]
    procedure AC04_SameStatus_ChangesNothing()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        Response: JsonObject;
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::"Under Development", true);

        Response := Lib.SetBomStatus(BomNo, '', 'UnderDevelopment', false);

        Lib.AssertSuccess(Response);
        Assert.IsFalse(Lib.GetBoolean(Response, 'changed'), 'changed');
        Assert.IsTrue(Lib.GetText(Response, 'message').Contains(Lib.ExpectedText('Nothing was changed.', 'Engu var breytt.')), 'unchanged message');
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::"Under Development", Header.Status, 'status');
        Lib.Sweep();
    end;

    [Test]
    procedure AC05_VersionChangesWithoutTouchingTheHeader()
    var
        Header: Record "Production BOM Header";
        Version: Record "Production BOM Version";
        BomNo: Code[20];
        ItemNo: Code[20];
        Response: JsonObject;
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        ItemNo := Lib.NewNo();
        Lib.CreateItem(ItemNo, '', '');
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);
        Lib.CreateBomVersion(BomNo, 'V1', Enum::"BOM Status"::"Under Development");
        Lib.CreateBomLine(BomNo, 'V1', 10000, Enum::"Production BOM Line Type"::Item, ItemNo);

        Response := Lib.SetBomStatus(BomNo, 'V1', 'Certified', false);

        Lib.AssertSuccess(Response);
        Assert.AreEqual('V1', Lib.GetText(Response, 'versionCode'), 'versionCode');
        Assert.IsFalse(Lib.HasProperty(Response, 'lowLevelCode'), 'version answer has no lowLevelCode');
        Assert.IsFalse(Lib.HasProperty(Response, 'usedOnItems'), 'version answer has no usedOnItems');
        Version.Get(BomNo, 'V1');
        Assert.AreEqual(Version.Status::Certified, Version.Status, 'version status');
        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::New, Header.Status, 'header status');
        Lib.Sweep();
    end;

    [Test]
    procedure AC05_MissingVersion_IsRecordNotFound()
    var
        BomNo: Code[20];
        Response: JsonObject;
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);

        Response := Lib.SetBomStatus(BomNo, 'MISSING', 'Certified', false);

        Lib.AssertRefusal(Response, 'RecordNotFound', 'MISSING');
        Assert.AreEqual('versionCode', Lib.GetText(Response, 'parameter'), 'parameter');
        Lib.Sweep();
    end;

    [Test]
    procedure AC08_ClosedAndNewAndOtherText_AreInvalid()
    var
        Header: Record "Production BOM Header";
        BomNo: Code[20];
        Response: JsonObject;
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);

        Response := Lib.SetBomStatus(BomNo, '', 'Closed', false);
        Lib.AssertRefusal(Response, 'InvalidParameter', Lib.ExpectedText('not supported', 'ekki studd'));
        Assert.IsTrue(Lib.GetText(Response, 'nextStep').Contains(Lib.ExpectedText('screen', 'skjás')), 'closed nextStep');

        Response := Lib.SetBomStatus(BomNo, '', 'New', false);
        Lib.AssertRefusal(Response, 'InvalidParameter', Lib.ExpectedText('not supported', 'ekki studd'));
        Assert.IsTrue(Lib.GetText(Response, 'nextStep').Contains('Certified'), 'new nextStep');

        Response := Lib.SetBomStatus(BomNo, '', 'Released', false);
        Lib.AssertRefusal(Response, 'InvalidParameter', Lib.ExpectedText('not supported', 'ekki studd'));

        Header.Get(BomNo);
        Assert.AreEqual(Header.Status::New, Header.Status, 'status unchanged');
        Lib.Sweep();
    end;

    [Test]
    procedure AC09_MissingAndUnknownParameters()
    var
        Request: JsonObject;
        Response: JsonObject;
        BomNo: Code[20];
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();

        Request.Add('status', 'Certified');
        Response := Lib.Invoke(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request, true);
        Lib.AssertRefusal(Response, 'MissingParameter', 'no');

        Clear(Request);
        Request.Add('no', BomNo);
        Response := Lib.Invoke(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request, true);
        Lib.AssertRefusal(Response, 'MissingParameter', 'status');

        Response := Lib.SetBomStatus(Lib.NewNo(), '', 'Certified', true);
        Lib.AssertRefusal(Response, 'RecordNotFound', Lib.ExpectedText('not found', 'fannst ekki'));
        Assert.AreEqual('no', Lib.GetText(Response, 'parameter'), 'parameter');

        Clear(Request);
        Request.Add('status', 'Certified');
        Request.Add('extra', 'x');
        Response := Lib.Invoke(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request, true);
        // Strict Foundation returns UnknownParameter before app validation. Non-strict Foundation
        // collects the undeclared key with the missing no. Nothing is written either way.
        if Lib.GetText(Response, 'code') = 'MultipleErrors' then
            Lib.AssertRefusal(Response, 'MultipleErrors', 'UnknownParameter')
        else begin
            Lib.AssertRefusal(Response, 'UnknownParameter', 'extra');
            Assert.AreEqual('extra', Lib.GetText(Response, 'parameter'), 'unknown parameter');
        end;

        Clear(Request);
        Request.Add('no', BomNo);
        Request.Add('status', 'Certified');
        Request.Add('extra', 'x');
        Response := Lib.Invoke(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request, true);
        Lib.AssertRefusal(Response, 'UnknownParameter', 'extra');
        Lib.Sweep();
    end;

    [Test]
    procedure AC09_SeveralDeclaredErrors_AreCollected()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request.Add('status', 'Released');
        Response := Lib.Invoke(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request, true);
        Lib.AssertRefusal(Response, 'MultipleErrors', 'MissingParameter');
        Lib.AssertRefusal(Response, 'MultipleErrors', 'InvalidParameter');
    end;

    [Test]
    procedure AC09_CodeLongerThanTwenty_IsInvalidParameterFormat()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request.Add('no', '123456789012345678901');
        Request.Add('status', 'Certified');
        Response := Lib.Invoke(Enum::"Message Type ori"::"Manufacturing.ProductionBOM.SetStatus", Request, true);
        Lib.AssertRefusal(Response, 'InvalidParameterFormat', '20');
    end;

    [Test]
    procedure AC15_IcelandicClosedRefusal()
    var
        SavedLanguageId: Integer;
        Response: JsonObject;
        BomNo: Code[20];
    begin
        Lib.Sweep();
        BomNo := Lib.NewNo();
        Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);
        SavedLanguageId := GlobalLanguage();
        GlobalLanguage(1039);
        Response := Lib.SetBomStatus(BomNo, '', 'Closed', true);
        GlobalLanguage(SavedLanguageId);

        Lib.AssertRefusal(Response, 'InvalidParameter', 'ekki studd');
        Assert.IsTrue(Lib.GetText(Response, 'nextStep').Contains('skjás'), 'Icelandic closed reason');
        Lib.Sweep();
    end;

    /// <summary>Verifies localized explanations and rollback for a missing BOM component number.</summary>
    [Test]
    procedure AC15_BlankComponentNumber_UsesSessionLanguage()
    var
        Header: Record "Production BOM Header";
        ProductionBOMLine: Record "Production BOM Line";
        Response: JsonObject;
        LanguageIds: List of [Integer];
        BomNo: Code[20];
        OriginalLanguageId: Integer;
        LanguageId: Integer;
        ExpectedExplanation: Text;
        ExpectedFieldPortion: Text;
    begin
        OriginalLanguageId := GlobalLanguage();
        LanguageIds.Add(1033);
        LanguageIds.Add(1039);
        foreach LanguageId in LanguageIds do begin
            // [GIVEN] An owned BOM with a blank component number that standard certification refuses.
            Lib.Sweep();
            BomNo := Lib.NewNo();
            Lib.CreateBomHeader(BomNo, Enum::"BOM Status"::New, true);
            Lib.CreateBomLine(BomNo, '', 10000, Enum::"Production BOM Line Type"::Item, '');

            // [WHEN] Certification runs in each supported session language.
            GlobalLanguage(LanguageId);
            Response := Lib.SetBomStatus(BomNo, '', 'Certified', false);
            // The captions are read while the session language is still active.
            ExpectedFieldPortion := ProductionBOMLine.FieldCaption("No.") + Lib.ExpectedText(' in ', ' í ') + ProductionBOMLine.TableCaption();
            GlobalLanguage(OriginalLanguageId);

            // [THEN] The explanation is localized while the platform error, status and context remain safe.
            Lib.AssertRefusal(Response, 'BusinessCentralError', '');
            if LanguageId = 1039 then
                ExpectedExplanation := 'Nr. verður að hafa gildi á línu framleiðsluuppskriftarinnar.'
            else
                ExpectedExplanation := 'No. must have a value on the production BOM line.';
            Assert.IsTrue(Lib.GetText(Response, 'error').StartsWith(ExpectedExplanation), 'The session-language explanation precedes the platform error.');
            Assert.IsTrue(PlatformErrorPart(Lib.GetText(Response, 'error'), ExpectedExplanation).Contains(ExpectedFieldPortion), 'The platform error must name the field and table in the session language: ' + ExpectedFieldPortion);
            Header.Get(BomNo);
            Assert.AreEqual(Header.Status::New, Header.Status, 'A failed certification must leave the status unchanged.');
            Assert.IsFalse(Context.IsActive(), 'The certification context must be clear after a refusal.');
            Lib.Sweep();
        end;
    end;

    /// <summary>Verifies that a caption found only in the explanation or the record key is not accepted as the platform error.</summary>
    [Test]
    procedure Scenario_AC05_CaptionOnlyInExplanation_NotAccepted()
    var
        Explanation: Text;
        FieldPortion: Text;
    begin
        // [GIVEN] An explanation and a field portion that are both session-language independent literals.
        Explanation := 'Nr. verður að hafa gildi á línu framleiðsluuppskriftarinnar.';
        FieldPortion := 'Nr. í Framl.uppskriftarlína';

        // [WHEN] The caption occurs only in the explanation, or only in the record key.
        // [THEN] The platform-error part does not contain the field portion.
        Assert.IsFalse(PlatformErrorPart(Explanation + ' Villa í kerfi.', Explanation).Contains(FieldPortion), 'Caption only in the explanation must fail.');
        Assert.IsFalse(PlatformErrorPart(Explanation + ' Villa Nr. framleiðsluuppskriftar=''X''.', Explanation).Contains(FieldPortion), 'Caption only in the key must fail.');
        Assert.IsTrue(PlatformErrorPart(Explanation + ' Tilgreina verður Nr. í Framl.uppskriftarlína Nr.', Explanation).Contains(FieldPortion), 'The real platform wording must pass.');
    end;

    local procedure PlatformErrorPart(ErrorText: Text; ExpectedExplanation: Text): Text
    begin
        if ErrorText.StartsWith(ExpectedExplanation) then
            exit(CopyStr(ErrorText, StrLen(ExpectedExplanation) + 2));
        exit(ErrorText);
    end;

    local procedure ResponseTextContains(ResponseJson: JsonObject; Fragment: Text): Boolean
    var
        ResponseText: Text;
    begin
        ResponseJson.WriteTo(ResponseText);
        exit(ResponseText.Contains(Fragment));
    end;
}
