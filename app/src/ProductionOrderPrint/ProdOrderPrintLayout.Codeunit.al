namespace Origo.Bifrost.Manufacturing;

using Microsoft.Foundation.Reporting;
using System.Environment.Configuration;
using System.Reflection;

/// <summary>
/// Chooses the layout of one production order print. A layout named on the report selection line wins, then the layout
/// the company uses for the report. An Excel layout cannot become a PDF, so the report's Word layout, or an RDLC layout
/// that is not obsolete, takes its place for this call only. The choice is held in session memory; no layout table is written.
/// </summary>
codeunit 10077460 "Prod Order Print Layout ori"
{
    Access = Internal;
    Permissions = tabledata "Report Layout Selection" = R;

    var
        DesignTimeSelection: Codeunit "Design-time Report Selection";

    /// <summary>Prepares the layout for the next render of the report in this session.</summary>
    /// <param name="ReportSelections">The report selection line; without a layout for a report that has no selection.</param>
    /// <returns>False when the report has no layout that can give a PDF.</returns>
    internal procedure Prepare(ReportSelections: Record "Report Selections"): Boolean
    var
        ReportLayoutList: Record "Report Layout List";
    begin
        Reset();
        if ReportSelections."Report Layout Name" <> '' then begin
            ReportLayoutList.SetRange("Report ID", ReportSelections."Report ID");
            ReportLayoutList.SetRange(Name, ReportSelections."Report Layout Name");
            if not IsNullGuid(ReportSelections."Report Layout AppID") then
                ReportLayoutList.SetRange("Application ID", ReportSelections."Report Layout AppID");
            if ReportLayoutList.FindFirst() then
                if ReportLayoutList."Layout Format" = ReportLayoutList."Layout Format"::Excel then
                    exit(UsePdfLayout(ReportSelections."Report ID"));
            DesignTimeSelection.SetSelectedLayout(ReportSelections."Report Layout Name", ReportSelections."Report Layout AppID");
            exit(true);
        end;
        if ReportSelections."Custom Report Layout Code" <> '' then begin
            DesignTimeSelection.SetSelectedCustomLayout(ReportSelections."Custom Report Layout Code");
            exit(true);
        end;
        if CompanyUsesExcel(ReportSelections."Report ID") then
            exit(UsePdfLayout(ReportSelections."Report ID"));
        exit(true);
    end;

    /// <summary>Forgets the layout prepared for this session.</summary>
    internal procedure Reset()
    begin
        DesignTimeSelection.ClearLayoutSelection();
    end;

    local procedure CompanyUsesExcel(ReportId: Integer): Boolean
    var
        ReportLayoutSelection: Record "Report Layout Selection";
        ReportMetadata: Record "Report Metadata";
        CompanySelected: Boolean;
        IsExcel: Boolean;
    begin
        CompanySelected := ReportLayoutSelection.Get(ReportId, CopyStr(CompanyName(), 1, MaxStrLen(ReportLayoutSelection."Company Name")));
        if CompanySelected then
            if ReportLayoutSelection.Type = ReportLayoutSelection.Type::"Custom Layout" then
                exit(false);
        if FindSelectedFormat(ReportId, IsExcel) then
            exit(IsExcel);
        if CompanySelected then
            exit(ReportLayoutSelection.Type = ReportLayoutSelection.Type::"Excel Layout");
        ReportMetadata.SetLoadFields(DefaultLayout);
        if ReportMetadata.Get(ReportId) then
            exit(ReportMetadata.DefaultLayout = ReportMetadata.DefaultLayout::Excel);
    end;

    local procedure FindSelectedFormat(ReportId: Integer; var IsExcel: Boolean): Boolean
    var
        ReportLayoutList: Record "Report Layout List";
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        CurrentCompany: Text[30];
        AnyUser: Guid;
    begin
        CurrentCompany := CopyStr(CompanyName(), 1, MaxStrLen(CurrentCompany));
        if not TenantReportLayoutSelection.Get(ReportId, CurrentCompany, UserSecurityId()) then
            if not TenantReportLayoutSelection.Get(ReportId, CurrentCompany, AnyUser) then
                if not TenantReportLayoutSelection.Get(ReportId, '', AnyUser) then
                    exit(false);
        ReportLayoutList.SetRange("Report ID", ReportId);
        ReportLayoutList.SetRange(Name, TenantReportLayoutSelection."Layout Name");
        ReportLayoutList.SetRange("Application ID", TenantReportLayoutSelection."App ID");
        if not ReportLayoutList.FindFirst() then
            exit(false);
        IsExcel := ReportLayoutList."Layout Format" = ReportLayoutList."Layout Format"::Excel;
        exit(true);
    end;

    local procedure UsePdfLayout(ReportId: Integer): Boolean
    var
        ReportLayoutList: Record "Report Layout List";
    begin
        ReportLayoutList.SetRange("Report ID", ReportId);
        ReportLayoutList.SetRange(IsObsolete, false);
        ReportLayoutList.SetRange("Layout Format", ReportLayoutList."Layout Format"::Word);
        if not FindLayout(ReportLayoutList) then begin
            ReportLayoutList.SetRange("Layout Format", ReportLayoutList."Layout Format"::RDLC);
            if not FindLayout(ReportLayoutList) then
                exit(false);
        end;
        DesignTimeSelection.SetSelectedLayout(ReportLayoutList.Name, ReportLayoutList."Application ID");
        exit(true);
    end;

    /// <summary>Prefers the layout that comes with the report over one a user added.</summary>
    local procedure FindLayout(var ReportLayoutList: Record "Report Layout List"): Boolean
    begin
        ReportLayoutList.SetRange("User Defined", false);
        if ReportLayoutList.FindFirst() then
            exit(true);
        ReportLayoutList.SetRange("User Defined");
        exit(ReportLayoutList.FindFirst());
    end;
}
