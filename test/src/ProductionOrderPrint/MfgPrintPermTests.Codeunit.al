namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Foundation.Reporting;
using Origo.Bifrost;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

/// <summary>Issue 27, AC1 and AC6: who can print. The Bifrost read role opens the type; the Business Central role opens the data and the report.</summary>
codeunit 97612 "Mfg Print Perm Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Data: Codeunit "Mfg Test Data ori";
        Fixture: Codeunit "Mfg Print Fixture ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Assert: Codeunit "Library Assert";
        Prefix: Code[10];

    /// <summary>AC1: the Bifrost read role and a read-only Business Central role print all four documents.</summary>
    [Test]
    procedure I27_AC1_ReadRolesPrintEveryDocument()
    var
        Response: JsonObject;
        DocumentName: Text;
        Raw: Text;
    begin
        Seed();
        foreach DocumentName in 'jobCard|materialRequisition|shortageList|pickingList'.Split('|') do begin
            Lower('D365 READ', true);
            Response := Print(DocumentName, 1033);
            LowerPermissions.SetOutsideO365Scope();
            Response.WriteTo(Raw);
            Assert.AreEqual('Success', Data.TextValue(Response, 'status'), DocumentName + ': ' + CopyStr(Raw, 1, 800));
            Assert.IsTrue(Data.TextValue(Response, 'contentBase64').StartsWith('JVBER'), DocumentName + ' is a PDF.');
        end;
        Fixture.Cleanup(Prefix);
    end;

    /// <summary>AC1, AC6: the Bifrost read role alone opens no Microsoft data.</summary>
    [Test]
    procedure I27_AC1_WithoutBusinessCentralRoleDenied()
    begin
        Seed();
        AssertDenied('', true, 'You do not have permission to read production orders and report selections in Business Central.', 'Þú hefur ekki heimild til að lesa framleiðslupantanir og skýrsluval í Business Central.');
        Fixture.Cleanup(Prefix);
    end;

    /// <summary>AC6: a right that is missing inside the report is PermissionDenied, not a failed report.</summary>
    [Test]
    procedure I27_AC6_MissingRightInsideReportDenied()
    begin
        Seed();
        // Business Central's own text follows the colon.
        AssertDenied('Mfg PrtOrd Tst ori', true, 'You do not have permission to print this document: ', 'Þú hefur ekki heimild til að prenta þetta skjal: ');
        Fixture.Cleanup(Prefix);
    end;

    /// <summary>AC6: a Business Central role without the Bifrost Manufacturing read role is refused. Issue 103, AC1 and AC4: the refusal names every permission set that opens printing.</summary>
    [Test]
    procedure I27_AC6_WithoutBifrostReadRoleDenied()
    begin
        Seed();
        AssertDenied('D365 READ', false, 'The Manufacturing read role is required.', 'Leshlutverk framleiðslu er áskilið.');
        Fixture.Cleanup(Prefix);
    end;

    /// <summary>Issue 103, AC3: the errors chapter gives the same next step as the refusal, in English in both languages.</summary>
    [Test]
    procedure I103_AC3_HelpGivesTheNextStepOfTheRefusal()
    var
        Names: JsonArray;
        Request: JsonObject;
        LanguageId: Integer;
        Languages: List of [Integer];
        Raw: Text;
        NextStepInHelpMsg: Label 'The help in language %1 gives the next step of the refusal.', Locked = true;
    begin
        Names.Add('Manufacturing.ProductionOrder.Print');
        Request.Add('messageTypes', Names);
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Data.Invoke("Message Type ori"::"Help.Implementation.Get", Request, LanguageId, true).WriteTo(Raw);
            Assert.IsTrue(Raw.Contains(DeniedNextStep(1033)), StrSubstNo(NextStepInHelpMsg, LanguageId));
        end;
    end;

    local procedure Seed()
    var
        Selections: Record "Report Selections";
    begin
        Prefix := CopyStr('X27' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 10);
        Fixture.Seed(Prefix);
        // Test isolation restores the company's own lines.
        Selections.SetFilter(Usage, '%1|%2|%3', Selections.Usage::M1, Selections.Usage::M2, Selections.Usage::M3);
        Selections.DeleteAll(false);
        AddSelection("Report Selection Usage"::M1, 99000762);
        AddSelection("Report Selection Usage"::M2, 99000765);
        AddSelection("Report Selection Usage"::M3, 99000788);
        Commit();
    end;

    local procedure AddSelection(Usage: Enum "Report Selection Usage"; ReportId: Integer)
    var
        Selections: Record "Report Selections";
    begin
        Selections.Init();
        Selections.Usage := Usage;
        Selections.Sequence := '1';
        Selections."Report ID" := ReportId;
        Selections.Insert(false);
    end;

    local procedure Lower(BusinessCentralRole: Code[20]; WithReadRole: Boolean)
    begin
        LowerPermissions.SetExactPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Mfg PrtRun Tst ori');
        if BusinessCentralRole <> '' then
            LowerPermissions.AddPermissionSet(BusinessCentralRole);
        if WithReadRole then
            LowerPermissions.AddPermissionSet('BIFROST Read ori');
    end;

    local procedure AssertDenied(BusinessCentralRole: Code[20]; WithReadRole: Boolean; EnglishError: Text; IcelandicError: Text)
    var
        ExpectedError: Text;
        Response: JsonObject;
        LanguageId: Integer;
        Languages: List of [Integer];
        ErrorTextMsg: Label 'Error text in language %1.', Locked = true;
        NextStepMsg: Label 'Next step in language %1.', Locked = true;
    begin
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Lower(BusinessCentralRole, WithReadRole);
            Response := Print('jobCard', LanguageId);
            LowerPermissions.SetOutsideO365Scope();
            Data.AssertRefusal(Response, 'PermissionDenied');
            ExpectedError := EnglishError;
            if LanguageId = 1039 then
                ExpectedError := IcelandicError;
            if ExpectedError.EndsWith(': ') then
                Assert.IsTrue(Data.TextValue(Response, 'error').StartsWith(ExpectedError), Data.TextValue(Response, 'error'))
            else
                Assert.AreEqual(ExpectedError, Data.TextValue(Response, 'error'), StrSubstNo(ErrorTextMsg, LanguageId));
            Assert.AreEqual(DeniedNextStep(LanguageId), Data.TextValue(Response, 'nextStep'), StrSubstNo(NextStepMsg, LanguageId));
            Assert.IsFalse(Response.Contains('contentBase64'), 'A refusal carries no PDF.');
        end;
    end;

    local procedure DeniedNextStep(LanguageId: Integer): Text
    begin
        if LanguageId = 1039 then
            exit('Biddu kerfisstjóra um eina af heimildasamstæðunum BIFROST Read ori, BIFROST Full ori eða BIFROST Mfg ori og um Business Central hlutverk sem má lesa framleiðslupantanir og keyra skýrsluna.');
        exit('Ask an administrator for one of the permission sets BIFROST Read ori, BIFROST Full ori or BIFROST Mfg ori, and for a Business Central role that can read production orders and run the report.');
    end;

    local procedure Print(DocumentName: Text; LanguageId: Integer): JsonObject
    var
        Body: JsonObject;
    begin
        Body.Add('no', Fixture.OrderNo(Prefix, 'A'));
        Body.Add('document', DocumentName);
        exit(Data.Invoke("Message Type ori"::"Manufacturing.ProductionOrder.Print", Body, LanguageId, false));
    end;
}
