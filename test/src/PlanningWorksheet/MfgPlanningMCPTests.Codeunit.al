namespace Origo.Bifrost.Manufacturing.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Requisition;
using Microsoft.Sales.Document;
using System.TestLibraries.Utilities;

/// <summary>Creates and removes owned raw-data fixtures for external issue 31 MCP verification.</summary>
codeunit 97689 "Mfg Planning MCP Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;

    [Test]
    procedure Seed()
    var
        Fixture: Record "Mfg Planning MCP Fixture ori";
        Item: Record Item;
        Sales: Record "Sales Header";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
        Lib: Codeunit "Mfg Planning Test Lib ori";
        Assert: Codeunit "Library Assert";
    begin
        // Story #31 AC01 MCP | Time: WorkDate +2M | Risk: fixture left until Cleanup is called.
        Assert.IsFalse(Fixture.Get('CARRYOUT31'), 'Clean the previous owned fixture before reseeding.');
        Lib.CalculateDemand(Item, Sales, Batch, Line);
        Fixture.Init();
        Fixture."Primary Key" := 'CARRYOUT31';
        Fixture."Template Name" := Batch."Worksheet Template Name";
        Fixture."Batch Name" := Batch.Name;
        Fixture."Item No." := Item."No.";
        Fixture."Sales No." := Sales."No.";
        Fixture."Line No." := Line."Line No.";
        Fixture.Insert();
        Commit();
    end;

    [Test]
    procedure Cleanup()
    var
        Fixture: Record "Mfg Planning MCP Fixture ori";
        Sales: Record "Sales Header";
        Batch: Record "Requisition Wksh. Name";
        Lib: Codeunit "Mfg Planning Test Lib ori";
        Schedule: Codeunit "Mfg Schedule Test Lib ori";
        Demand: Codeunit "Mfg Demand Test Lib ori";
        Assert: Codeunit "Library Assert";
        ItemNos: List of [Code[20]];
    begin
        // Story #31 AC01 MCP | Time: none | Risk: deletes only the marker-owned fixture.
        if not Fixture.Get('CARRYOUT31') then
            exit;
        Assert.IsTrue(CopyStr(Fixture."Template Name", 1, 1) = 'X', 'Only owned templates may be removed.');
        Batch."Worksheet Template Name" := Fixture."Template Name";
        Batch.Name := Fixture."Batch Name";
        Lib.CleanupWorksheet(Batch);
        Schedule.Cleanup(Fixture."Item No.");
        ItemNos.Add(Fixture."Item No.");
        if Sales.Get(Sales."Document Type"::Order, Fixture."Sales No.") then
            Demand.Cleanup(Sales, ItemNos);
        Fixture.Delete();
        Commit();
    end;
}
