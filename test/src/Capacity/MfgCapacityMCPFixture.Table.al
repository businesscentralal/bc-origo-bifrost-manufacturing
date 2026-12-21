namespace Origo.Bifrost.Manufacturing.Test;

/// <summary>Own-tenant test-only capacity fixture; stage 1 removes its raw data after MCP reads.</summary>
table 97673 "Mfg Capacity MCP Fixture ori"
{
    DataClassification = CustomerContent;
    Caption = 'Capacity MCP fixture', Locked = true;
    fields
    {
        field(1; Code; Code[10])
        {
            Caption = 'Code', Locked = true;
        }
        field(2; Stage; Integer)
        {
            Caption = 'Stage', Locked = true;
        }
    }
    keys
    {
        key(PK; Code) { Clustered = true; }
    }
    trigger OnInsert()
    var
        Fixture: Codeunit "Mfg Capacity Test Lib ori";
    begin
        if not (Code in ['X30MCPW', 'X30MCPI']) then
            Error('Only issue 30 MCP prefixes are allowed.');
        if Stage <> 0 then
            Error('Start at stage zero.');
        Fixture.Seed(Code, true);
    end;
    trigger OnModify()
    var
        Previous: Record "Mfg Capacity MCP Fixture ori";
        Fixture: Codeunit "Mfg Capacity Test Lib ori";
    begin
        Previous.SetLoadFields(Stage);
        Previous.Get(Code);
        if Stage = Previous.Stage then
            exit;
        if (Stage <> 1) or (Previous.Stage <> 0) then
            Error('Advance from stage zero to one to clean the fixture.');
        Fixture.Cleanup(Code);
    end;
    trigger OnDelete()
    var
        Fixture: Codeunit "Mfg Capacity Test Lib ori";
    begin
        Fixture.Cleanup(Code);
    end;
}
