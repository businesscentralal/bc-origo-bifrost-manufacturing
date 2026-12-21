namespace Origo.Bifrost.Manufacturing.Test;

using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>Issue 31 AC06: read and API roles cannot bypass the manufacturing write gate.</summary>
codeunit 97687 "Mfg Planning Perm Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Data: Codeunit "Mfg Test Data ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Logger: Codeunit "Mfg Reopen Fixture ori";
        Assert: Codeunit "Library Assert";

    [Test]
    procedure AC06_ReadRoleIsRefused()
    begin
        // Story #31 AC06 | Time: none | Risk: native broad execute grants.
        CheckRefusal('BIFROST Read ori');
    end;

    [Test]
    procedure AC06_NoManufacturingRoleIsRefused()
    begin
        // Story #31 AC06 | Time: none | Risk: native broad execute grants.
        CheckRefusal('BIFROST API ori');
    end;

    local procedure CheckRefusal(Role: Code[20])
    var
        Discovery: Interface "Msg Interface ori";
        Request: JsonObject;
        Response: JsonObject;
        MessageId: Guid;
        LanguageId: Integer;
        Enabled: Boolean;
    begin
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                LowerPermissions.SetOutsideO365Scope();
                Commit();
                LowerPermissions.SetExactPermissionSet(Role);
                LowerPermissions.AddPermissionSet('D365 BASIC');
                LowerPermissions.AddPermissionSet('D365PREM MFG, EDIT');
                LowerPermissions.AddPermissionSet('D365 SALES DOC, EDIT');
                Discovery := "Message Type ori"::"Manufacturing.PlanningWorksheet.CarryOut";
                Enabled := Discovery.IsEnabled();
                Request.Add('expectedCount', 1);
                Response := Data.Invoke("Message Type ori"::"Manufacturing.PlanningWorksheet.CarryOut", Request, LanguageId, false, MessageId);
                LowerPermissions.SetOutsideO365Scope();
                Assert.IsFalse(Enabled, 'Read and API roles must not discover this write as enabled.');
                Data.AssertRefusal(Response, 'PermissionDenied');
                Logger.AssertLoggedError(MessageId, 'PermissionDenied');
                Clear(Request);
            end;
    end;
}
