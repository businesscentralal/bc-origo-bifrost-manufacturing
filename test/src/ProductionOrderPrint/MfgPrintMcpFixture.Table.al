namespace Origo.Bifrost.Manufacturing.Test;

/// <summary>Issue 27, test only: inserting a row creates the print orders of its prefix, Stage 1 or deleting the row removes them. The public Test.Records.Set runs the triggers.</summary>
table 97600 "Mfg Print MCP Fixture ori"
{
    Caption = 'Manufacturing print MCP fixture', Locked = true;
    DataClassification = CustomerContent;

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
        key(PK; Code)
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    var
        Fixture: Codeunit "Mfg Print Fixture ori";
    begin
        Fixture.Seed(Code);
    end;

    trigger OnModify()
    var
        Fixture: Codeunit "Mfg Print Fixture ori";
    begin
        if Stage = 1 then
            Fixture.Cleanup(Code);
    end;

    trigger OnDelete()
    var
        Fixture: Codeunit "Mfg Print Fixture ori";
    begin
        Fixture.Cleanup(Code);
    end;
}
