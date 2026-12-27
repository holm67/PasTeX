unit BibliographyForm;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Forms, Controls, StdCtrls, PreambleModel, TeXDocument;
type
  TBibliographyForm=class(TForm)
  private
    FBibTeX,FBibLaTeX,FCitations:TStringList;
    FDirectory:string;
    FConfigured:Boolean;
    procedure Browse(Sender:TObject);
    procedure BackendChanged(Sender:TObject);
    procedure StyleChanged(Sender:TObject);
  public
    Databases,Style,Backend,CitationStyle:TComboBox;
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure Load(const Source:string; const Directory:string='');
    function Apply(Document:TTeXDocument; InsertIndex:Integer; MoveList:Boolean=False):Integer;
    property Configured:Boolean read FConfigured;
  end;
implementation
uses Dialogs, Math, StrUtils, TeXMacros, TeXInputs, TeXBibliography, TeXInstalledStyles, SourceRanges, UITheme;

const SameStyle='Same as bibliography';

constructor TBibliographyForm.Create(AOwner:TComponent);
var B:TButton;
  function Button(const Title:string; X,Y:Integer):TButton;
  begin
    Result:=TButton.Create(Self); Result.Parent:=Self; Result.SetBounds(X,Y,90,32); Result.Caption:=Title;
  end;
  function Combo(const Title,Items:string; Top:Integer):TComboBox;
  var L:TLabel;
  begin
    L:=TLabel.Create(Self); L.Parent:=Self; L.SetBounds(16,Top+6,170,24); L.Caption:=Title;
    Result:=TComboBox.Create(Self); Result.Parent:=Self; Result.SetBounds(190,Top,350,32);
    Result.Items.Delimiter:=';'; Result.Items.StrictDelimiter:=True; Result.Items.DelimitedText:=Items;
    if Result.Items.Count>0 then Result.ItemIndex:=0;
  end;
begin
  inherited CreateNew(AOwner); Caption:='Bibliography configuration'; Position:=poMainFormCenter; BorderStyle:=bsDialog;
  FBibTeX:=TStringList.Create; FBibLaTeX:=TStringList.Create; FCitations:=TStringList.Create;
  ClientWidth:=556; ClientHeight:=238;
  Databases:=Combo('Database files','references.bib',16); Databases.Width:=252;
  Databases.Hint:='Separate .bib files with commas'; Databases.ShowHint:=True;
  Button('Browse…',450,16).OnClick:=@Browse;
  Backend:=Combo('Backend','BibTeX;biblatex / Biber;biblatex / BibTeX',58);
  Backend.Style:=csDropDownList; Backend.OnChange:=@BackendChanged;
  Style:=Combo('Bibliography style','',100); Style.Text:='plain'; Style.OnChange:=@StyleChanged;
  CitationStyle:=Combo('Citation style',SameStyle,142); CitationStyle.Enabled:=False;
  B:=Button('Apply',350,190); B.Default:=True; B.ModalResult:=mrOK;
  B:=Button('Cancel',450,190); B.Cancel:=True; B.ModalResult:=mrCancel;
  ApplyTheme(Self);
end;
destructor TBibliographyForm.Destroy;
begin FCitations.Free; FBibLaTeX.Free; FBibTeX.Free; inherited Destroy; end;
function FileList:TStringList;
begin
  Result:=TStringList.Create;
  Result.Delimiter:=','; Result.StrictDelimiter:=True;
  {$IFDEF UNIX}Result.CaseSensitive:=True;{$ENDIF}
end;

procedure TBibliographyForm.Browse(Sender:TObject);
var Dialog:TOpenDialog; Files:TStringList; Path:string;
begin
  Dialog:=TOpenDialog.Create(Self); Files:=FileList;
  try
    Dialog.Title:='Select bibliography databases'; Dialog.Filter:='BibTeX databases (*.bib)|*.bib|All files|*';
    Dialog.InitialDir:=FDirectory; Dialog.Options:=Dialog.Options+[ofAllowMultiSelect,ofFileMustExist];
    if not Dialog.Execute then Exit;
    for Path in Dialog.Files do Files.Add(RelativeTeXPath(FDirectory,Path));
    Databases.Text:=Files.DelimitedText;
  finally Files.Free; Dialog.Free; end;
end;
procedure TBibliographyForm.BackendChanged(Sender:TObject);
var OldStyle,OldCitation,DefaultStyle:string;
begin
  OldStyle:=Style.Text; OldCitation:=CitationStyle.Text; CitationStyle.Items.Clear;
  if Backend.ItemIndex=0 then begin
    Style.Items.Assign(FBibTeX); CitationStyle.Enabled:=False; DefaultStyle:='plain';
    if (OldStyle='ieee') then OldStyle:='IEEEtran' else if OldStyle='apa' then OldStyle:='apalike';
  end else begin
    Style.Items.Assign(FBibLaTeX); CitationStyle.Enabled:=True; DefaultStyle:='numeric';
    if OldStyle='IEEEtran' then OldStyle:='ieee' else if OldStyle='apalike' then OldStyle:='apa';
  end;
  CitationStyle.Items.Add(SameStyle);
  if Backend.ItemIndex<>0 then CitationStyle.Items.AddStrings(FCitations);
  if CitationStyle.Items.IndexOf(OldCitation)>=0 then CitationStyle.Text:=OldCitation else CitationStyle.ItemIndex:=0;
  if Style.Items.IndexOf(OldStyle)>=0 then Style.Text:=OldStyle
  else if Style.Items.IndexOf(DefaultStyle)>=0 then Style.Text:=DefaultStyle
  else Style.Text:=DefaultStyle;
  StyleChanged(nil);
end;
procedure TBibliographyForm.StyleChanged(Sender:TObject);
begin
  if (Backend.ItemIndex=0) or (CitationStyle.Text<>SameStyle) or
     (FCitations.IndexOf(Style.Text)>=0) or (FBibLaTeX.IndexOf(Style.Text)<0) then Exit;
  { Some installed .bbx styles have no corresponding .cbx. Use a real
    citation style instead of requesting a nonexistent file from biblatex. }
  if FCitations.IndexOf('numeric')>=0 then CitationStyle.Text:='numeric'
  else if FCitations.Count>0 then CitationStyle.Text:=FCitations[0];
end;
procedure TBibliographyForm.Load(const Source:string; const Directory:string);
var P,I:Integer; Resource:TBibDirective; Model:TPreambleModel; Files:TStringList; Settings:TBibSettings;
begin
  FDirectory:=Directory; if FDirectory='' then FDirectory:=GetCurrentDir;
  InstalledBibliographyStyles(FDirectory,FBibTeX,FBibLaTeX,FCitations);
  Model:=TPreambleModel.Create; Files:=FileList;
  try
    Model.Load(TeXStylePreamble(Source)); I:=Model.PackageIndex('biblatex');
    if I>=0 then begin
      Settings:=BibSettings(TPackageOption(Model.Packages[I]).Options);
      Backend.ItemIndex:=1+Ord(Settings.Backend='bibtex');
    end else begin
      Settings:=Default(TBibSettings); Settings.Style:='plain'; Backend.ItemIndex:=0;
    end;
    P:=1;
    while NextBibDirective(Source,P,Resource) do case Resource.Name of
      'bibliographystyle':if I<0 then Settings.Style:=Trim(Resource.Value);
      else begin
        if (I<0) and ((Resource.Name='printbibliography') or (Copy(Resource.Name,1,3)='add')) then begin
          Backend.ItemIndex:=1; Settings.Style:='numeric';
        end;
        AddBibFiles(Resource,Files);
      end;
    end;
    FConfigured:=Files.Count>0;
    if FConfigured then Databases.Text:=Files.DelimitedText else Databases.Text:='references.bib';
    BackendChanged(nil); Style.Text:=Settings.Style; CitationStyle.ItemIndex:=0;
    if Settings.Citation<>'' then CitationStyle.Text:=Settings.Citation;
  finally Files.Free; Model.Free; end;
end;

function PackageOptions(const Existing,Backend,Style,Citation:string; NewPackage,BibOnly:Boolean):string;
var Item,Key,Value:string; Old:TBibSettings; P:Integer; ChangeBackend,ChangeStyle:Boolean;
  procedure Add(const S:string);
  begin
    if Result<>'' then Result:=Result+',';
    Result:=Result+S;
  end;
begin
  Old:=BibSettings(Existing);
  ChangeBackend:=NewPackage or (Old.Backend<>Backend);
  ChangeStyle:=NewPackage or (Old.Style<>Style) or (Old.Citation<>Citation);
  if not (ChangeBackend or ChangeStyle) then Exit(Existing);
  Result:=''; P:=1;
  while P<=Length(Existing) do begin
    Item:=NextTeXListItem(Existing,P);
    if SplitTeXOption(Item,Key,Value) then case Key of
      'backend':if ChangeBackend then Continue;
      'style','bibstyle','citestyle':if ChangeStyle then Continue;
    end;
    if Item<>'' then Add(Item);
  end;
  if ChangeBackend then Add('backend='+Backend);
  if ChangeStyle then begin
    if BibOnly then Add('bibstyle='+Style) else Add('style='+Style);
    if Citation<>'' then Add('citestyle='+Citation);
  end;
end;

function TBibliographyForm.Apply(Document:TTeXDocument; InsertIndex:Integer; MoveList:Boolean):Integer;
type
  TEntry=record
    Block:Integer;
    Command:TBibDirective;
    Original,Replacement:string;
  end;
var Model:TPreambleModel; Files,OldFiles,Resources:TStringList; Entries:array of TEntry;
    P,I,J,K,Count,ListIndex,ListCount,PackageIndex,Slot:Integer; Classic,FilesChanged,HasStyle:Boolean;
    EOL,Options,Cite,StyleName,Processor,Code,Names,Extra,Value,Header:string;
  procedure Collect(const Source:string; BlockIndex:Integer);
  var D:TBibDirective; Pos:Integer;
  begin
    Pos:=1;
    while NextBibDirective(Source,Pos,D) do begin
      if Count=Length(Entries) then SetLength(Entries,2*Count+8);
      with Entries[Count] do begin
        Command:=D; Block:=BlockIndex;
        Original:=Copy(Source,D.First,D.After-D.First); Replacement:=Original;
        case D.Name of
          'bibliographystyle':HasStyle:=True;
          'addbibresource','addglobalbib','addsectionbib':
            Resources.Add(Copy(Original,1,Length(Original)-Length(D.Value)-1));
          else if Block>=0 then begin
            Inc(ListCount);
            if (ListIndex<0) or (MoveList and (Block<InsertIndex)) then ListIndex:=Count;
          end;
        end;
        AddBibFiles(D,OldFiles);
      end;
      Inc(Count);
    end;
  end;
  function Resource(Index:Integer):string;
  var Match:Integer;
  begin
    if Index>=Files.Count then Exit('');
    Result:='\addbibresource{';
    { Keep per-file labels and locations with their resources after reordering. }
    if OldFiles.Count=Resources.Count then begin
      Match:=OldFiles.IndexOf(Files[Index]);
      if (Match<0) and (Index<Resources.Count) and (Files.IndexOf(OldFiles[Index])<0) then Match:=Index;
      if Match>=0 then Result:=Resources[Match];
    end;
    Result:=Result+Files[Index]+'}';
  end;
  function ValidName(const S:string):Boolean;
  begin Result:=(Pos('{',S)=0) and (Pos('}',S)=0) and (Pos('\',S)=0) and (Pos(#10,S)=0) and (Pos(#13,S)=0); end;
begin
  Classic:=Backend.ItemIndex=0;
  StyleName:=Trim(Style.Text); Cite:=Trim(CitationStyle.Text); if (Cite=SameStyle) or Classic then Cite:='';
  if StyleName='' then StyleName:=IfThen(Classic,'plain','numeric');
  if not ValidName(StyleName) or not ValidName(Cite) then raise Exception.Create('Enter a bibliography and citation style name.');
  EOL:=SourceLineBreak(Document.Preamble); Entries:=nil; Count:=0; ListIndex:=-1; ListCount:=0; HasStyle:=False;
  Model:=TPreambleModel.Create; Files:=FileList; OldFiles:=FileList; Resources:=TStringList.Create;
  try
    Collect(Document.Preamble,-1);
    for I:=0 to Document.Blocks.Count-1 do Collect(Document.Blocks[I],I);
    Files.DelimitedText:=Trim(Databases.Text); Names:='';
    for I:=0 to Files.Count-1 do begin
      Value:=Trim(Files[I]);
      if Value='' then raise Exception.Create('Enter a file name for each database.');
      if ExtractFileExt(Value)='' then Value:=Value+'.bib';
      Files[I]:=Value;
      if Names<>'' then Names:=Names+',';
      if SameText(ExtractFileExt(Value),'.bib') then Value:=ChangeFileExt(Value,'');
      Names:=Names+Value;
    end;
    if Files.Count=0 then raise Exception.Create('Enter at least one bibliography database.');
    FilesChanged:=not OldFiles.Equals(Files);
    if FilesChanged and not ValidName(Databases.Text) then raise Exception.Create('Enter database file names separated by commas.');
    Model.Load(Document.Preamble); PackageIndex:=Model.PackageIndex('biblatex');
    if Classic and Document.PreambleOnly then
      raise Exception.Create('Use biblatex for preamble resources or configure BibTeX in the main document.');
    if Classic and (PackageIndex>=0) and (ListCount>1) then
      raise Exception.Create('Choose biblatex to keep separate bibliography lists.');
    Code:='\printbibliography'; Slot:=0;
    if Classic then begin
      Code:='\bibliography{'+Names+'}';
      if not HasStyle then Code:='\bibliographystyle{'+StyleName+'}'+EOL+Code;
    end;
    for I:=0 to Count-1 do with Entries[I] do case Command.Name of
      'bibliographystyle':
        if not Classic then Replacement:=''
        else if Trim(Command.Value)<>StyleName then
          Replacement:=Copy(Original,1,Length(Original)-Length(Command.Value)-1)+StyleName+'}';
      'addbibresource','addglobalbib','addsectionbib':begin
        if Classic then Replacement:='' else if FilesChanged then Replacement:=Resource(Slot);
        Inc(Slot);
      end;
      else if Block<0 then begin
        if Classic or FilesChanged then Replacement:='';
      end else begin
        if Classic then begin
          if (Command.Name<>'bibliography') or FilesChanged or (not HasStyle and (I=ListIndex)) then Replacement:=Code;
        end else if Command.Name='bibliography' then Replacement:='\printbibliography';
        if I=ListIndex then begin
          Code:=Replacement;
          if MoveList then Replacement:='';
        end;
      end;
    end;
    Result:=-1; if ListIndex>=0 then Result:=Entries[ListIndex].Block;
    for I:=Count-1 downto 0 do with Entries[I] do if Replacement<>Original then begin
      if Block<0 then Value:=Document.Preamble else Value:=Document.Blocks[Block];
      Value:=ReplaceSourceRange(Value,Command.First-1,Command.After-1,Replacement);
      if Block<0 then Document.Preamble:=Value
      else if MoveList and (Block=Result) and (Trim(Value)='') then begin
        Document.Blocks.Delete(Block); if Block<InsertIndex then Dec(InsertIndex);
      end else Document.Blocks[Block]:=Value;
    end;
    Model.Load(Document.Preamble);
    if Classic then Model.RemovePackage('biblatex')
    else begin
      if PackageIndex<0 then Model.RemovePackage('natbib');
      Processor:=IfThen(Backend.ItemIndex=2,'bibtex','biber'); Options:='';
      if PackageIndex>=0 then Options:=TPackageOption(Model.Packages[PackageIndex]).Options;
      Model.SetPackage('biblatex',PackageOptions(Options,Processor,StyleName,Cite,PackageIndex<0,
        (FBibLaTeX.IndexOf(StyleName)>=0) and (FCitations.IndexOf(StyleName)<0)));
    end;
    Header:=Model.Source;
    if not Classic and (FilesChanged or (PackageIndex<0)) and (Slot<Files.Count) then begin
      Extra:=''; P:=PreambleInsertionPoint(Header);
      for J:=Slot to Files.Count-1 do Extra:=Extra+Resource(J)+EOL;
      InsertSourceLines(Header,P,Extra);
    end;
    Document.Preamble:=Header;
    if Document.PreambleOnly then Exit(-1);
    if MoveList or (Result<0) then begin
      Result:=EnsureRange(InsertIndex,0,Document.Blocks.Count);
      K:=Result-1;
      if (K>=0) and not EndsStr(EOL+EOL,Document.Blocks[K]) then begin
        Value:=Document.Blocks[K];
        if not EndsStr(EOL,Value) then Value:=Value+EOL;
        Document.Blocks[K]:=Value+EOL;
      end;
      Document.Blocks.Insert(Result,Code+EOL+EOL);
    end;
  finally Resources.Free; OldFiles.Free; Files.Free; Model.Free; end;
end;
end.
