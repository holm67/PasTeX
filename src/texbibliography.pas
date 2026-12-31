unit TeXBibliography;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes;
type
  TBibSettings=record
    Backend,Style,Citation,Sorting:string;
  end;
  TBibDirective=record
    Name,Value:string;
    First,After:Integer;
  end;
  TCitationSource=record
    Command,Keys,PreNote,PostNote:string;
    Starred:Boolean;
    OptionalCount:Integer;
  end;
  TReferenceFlag=(rfSingle,rfList,rfRange,rfPage,rfNumberOnly,rfNameOnly,rfCapital,rfLower,rfPlural);
  TReferenceFlags=set of TReferenceFlag;
function ReferenceFlags(const Command:string):TReferenceFlags;
function ReadReferenceKeys(const Source,Command:string; var P:Integer):string;
function ReadLabelKey(const Source:string; var P:Integer; Closed:PBoolean=nil; LabelType:PAnsiString=nil):string;
function IsCitationCommand(const Command:string):Boolean;
function IsLabelReference(const Command:string):Boolean;
function IsPageReference(const Command:string):Boolean;
function HasLabelReferences(const Source:string; PagesOnly:Boolean=False):Boolean;
function HasPageReferences(const Source:string):Boolean;
function ReferenceTitle(const Source:string):string;
function ReadCitation(const Source:string; out Citation:TCitationSource):Boolean;
function CitationSource(const Citation:TCitationSource):string;
function NextBibEntry(const Source:string; var P:Integer; out Kind,Key,Body:string):Boolean;
function ReadBibItem(const Source:string; var P:Integer; out LabelText:string; Counter:PInteger=nil):string;
function BibSettings(const Options:string):TBibSettings;
function NextBibDirective(const Source:string; var P:Integer; out Item:TBibDirective):Boolean;
procedure AddBibFiles(const Resource:TBibDirective; Files:TStrings);
function ReadBibResources(const Source,Command,Directory:string; var P:Integer; Files:TStrings):Boolean;
procedure BibliographyKeys(const Source,Directory:string; Dest:TStrings);
implementation
uses SysUtils, TeXMacros;
function ReadBibItem(const Source:string; var P:Integer; out LabelText:string; Counter:PInteger):string;
begin
  SkipTeXSpace(Source,P);
  { Only an unlabelled \bibitem steps the list counter. }
  if Copy(Source,P,1)='[' then LabelText:=ReadTeXGroup(Source,P,'[',']')
  else if Counter<>nil then begin Inc(Counter^); LabelText:=IntToStr(Counter^); end
  else LabelText:='';
  Result:=Trim(ReadTeXGroup(Source,P,'{','}'));
end;
function IsCitationCommand(const Command:string):Boolean;
begin
  Result:=(Command='cite') or (Command='citep') or (Command='citet') or
    (Command='autocite') or (Command='parencite') or (Command='textcite') or
    (Command='footcite') or (Command='footfullcite') or (Command='fullcite') or
    (Command='smartcite') or (Command='supercite') or (Command='nocite') or
    (Command='citeauthor') or (Command='citeyear') or (Command='citeyearpar') or
    (Command='citenum');
end;
function ReferenceFlags(const Command:string):TReferenceFlags;
begin
  case Command of
    'ref','vref','eqref','autoref','nameref':Result:=[rfSingle];
    'pageref':Result:=[rfSingle,rfPage];
    'cref':Result:=[rfList];
    'Cref':Result:=[rfList,rfCapital];
    'crefrange':Result:=[rfRange];
    'Crefrange':Result:=[rfRange,rfCapital];
    'labelcref':Result:=[rfList,rfNumberOnly];
    'cpageref':Result:=[rfList,rfPage];
    'Cpageref':Result:=[rfList,rfCapital,rfPage];
    'cpagerefrange':Result:=[rfRange,rfPage];
    'Cpagerefrange':Result:=[rfRange,rfCapital,rfPage];
    'labelcpageref':Result:=[rfList,rfNumberOnly,rfPage];
    'namecref':Result:=[rfNameOnly];
    'nameCref':Result:=[rfNameOnly,rfCapital];
    'lcnamecref':Result:=[rfNameOnly,rfLower];
    'namecrefs':Result:=[rfNameOnly,rfPlural];
    'nameCrefs':Result:=[rfNameOnly,rfPlural,rfCapital];
    'lcnamecrefs':Result:=[rfNameOnly,rfPlural,rfLower];
    else Result:=[];
  end;
end;
function IsLabelReference(const Command:string):Boolean;
begin Result:=ReferenceFlags(Command)<>[]; end;
function IsPageReference(const Command:string):Boolean;
begin Result:=rfPage in ReferenceFlags(Command); end;
function ReadReferenceKeys(const Source,Command:string; var P:Integer):string;
begin
  if (P<=Length(Source)) and (Source[P]='*') then Inc(P);
  Result:=ReadTeXGroup(Source,P,'{','}');
  if rfRange in ReferenceFlags(Command) then Result:=Result+','+ReadTeXGroup(Source,P,'{','}');
end;
function ReadLabelKey(const Source:string; var P:Integer; Closed:PBoolean; LabelType:PAnsiString):string;
var Kind:string;
begin
  Kind:=ReadTeXGroup(Source,P,'[',']');
  if LabelType<>nil then LabelType^:=Trim(Kind);
  Result:=ReadTeXGroup(Source,P,'{','}',False,Closed);
end;
function HasLabelReferences(const Source:string; PagesOnly:Boolean):Boolean;
var P:Integer; Command:string;
begin
  Result:=False;
  if PagesOnly then begin if Pos('pageref',Source)=0 then Exit; end
  else if Pos('ref',Source)=0 then Exit;
  P:=1;
  while NextTeXCommand(Source,P,Command) do
    if PagesOnly then begin if IsPageReference(Command) then Exit(True); end
    else if IsLabelReference(Command) then Exit(True);
end;
function HasPageReferences(const Source:string):Boolean;
begin Result:=HasLabelReferences(Source,True); end;
function ReferenceTitle(const Source:string):string;
var P,A,Q:Integer; Command:string;
begin
  Result:=Source; P:=1;
  while P<=Length(Result) do begin
    SkipTeXSpace(Result,P); if P>Length(Result) then Break;
    if Result[P]<>'\' then begin Inc(P); Continue; end;
    Q:=P; if SkipTeXLiteral(Result,Q) then begin P:=Q; Continue; end;
    A:=P; Command:=ReadTeXCommand(Result,P);
    if (Command='label') or (Command='index') then begin
      if Command='label' then ReadLabelKey(Result,P) else ReadTeXGroup(Result,P,'{','}');
      Delete(Result,A,P-A); P:=A;
    end;
  end;
end;
function ReadCitation(const Source:string; out Citation:TCitationSource):Boolean;
var P:Integer;
begin
  Citation:=Default(TCitationSource); P:=1; Citation.Command:=ReadTeXCommand(Source,P);
  Result:=IsCitationCommand(Citation.Command); if not Result then Exit;
  Citation.Starred:=Copy(Source,P,1)='*'; if Citation.Starred then Inc(P);
  SkipTeXSpace(Source,P);
  if Copy(Source,P,1)='[' then begin
    Citation.PostNote:=ReadTeXGroup(Source,P,'[',']'); Citation.OptionalCount:=1;
    SkipTeXSpace(Source,P);
    if Copy(Source,P,1)='[' then begin
      Citation.PreNote:=Citation.PostNote; Citation.PostNote:=ReadTeXGroup(Source,P,'[',']'); Citation.OptionalCount:=2;
    end;
  end;
  SkipTeXSpace(Source,P); Result:=Copy(Source,P,1)='{';
  if Result then begin Citation.Keys:=ReadTeXGroup(Source,P,'{','}'); Result:=Trim(Copy(Source,P,MaxInt))=''; end;
end;
function CitationSource(const Citation:TCitationSource):string;
begin
  Result:='\'+Citation.Command; if Citation.Starred then Result:=Result+'*';
  if (Citation.OptionalCount>=2) or (Citation.PreNote<>'') then Result:=Result+'['+Citation.PreNote+']['+Citation.PostNote+']'
  else if (Citation.OptionalCount=1) or (Citation.PostNote<>'') then Result:=Result+'['+Citation.PostNote+']';
  Result:=Result+'{'+Citation.Keys+'}';
end;
function NextBibEntry(const Source:string; var P:Integer; out Kind,Key,Body:string):Boolean;
var A,Depth:Integer; Closing:Char; Quoted:Boolean;
begin
  Result:=False; Key:='';
  while P<=Length(Source) do begin
    if Source[P]='%' then begin P:=TeXLineEnd(Source,P); Continue; end;
    if Source[P]<>'@' then begin Inc(P); Continue; end;
    Inc(P); A:=P; while (P<=Length(Source)) and (Source[P] in ['a'..'z','A'..'Z']) do Inc(P);
    Kind:=LowerCase(Copy(Source,A,P-A)); SkipTeXSpace(Source,P);
    if (Kind='') or (P>Length(Source)) or not (Source[P] in ['{','(']) then Continue;
    if Source[P]='{' then Closing:='}' else Closing:=')';
    Inc(P); A:=P; Depth:=0; Quoted:=False;
    while P<=Length(Source) do begin
      if (Depth=0) and not Quoted and (Source[P]=Closing) then Break;
      case Source[P] of
        '\':if P<Length(Source) then Inc(P);
        '"':if Depth=0 then Quoted:=not Quoted;
        '{':Inc(Depth);
        '}':if Depth>0 then Dec(Depth);
      end;
      Inc(P);
    end;
    Body:=Copy(Source,A,P-A); if P<=Length(Source) then Inc(P);
    if (Kind='comment') or (Kind='preamble') then Continue;
    if Kind='string' then Exit(True);
    A:=Pos(',',Body); if A=0 then Continue;
    Key:=Trim(Copy(Body,1,A-1)); if Key<>'' then Exit(True);
  end;
end;
function BibSettings(const Options:string):TBibSettings;
var P:Integer; Key,Value,BibStyle:string;
begin
  Result:=Default(TBibSettings); Result.Style:='numeric'; Result.Backend:='biber'; P:=1; BibStyle:='';
  while P<=Length(Options) do if SplitTeXOption(NextTeXListItem(Options,P),Key,Value) then
    case Key of
      'backend':Result.Backend:=Value;
      'style':Result.Style:=Value;
      'bibstyle':BibStyle:=Value;
      'citestyle':Result.Citation:=Value;
      'sorting':Result.Sorting:=Value;
    end;
  if BibStyle<>'' then begin
    if Result.Citation='' then Result.Citation:=Result.Style;
    Result.Style:=BibStyle;
  end;
end;
function ResourceNames(const Source,Command:string; var P:Integer; out Names:string):Boolean;
var Closed:Boolean;
begin
  case Command of
    'addbibresource','addglobalbib','addsectionbib':ReadTeXGroup(Source,P,'[',']');
    'bibliography':;
    else Exit(False);
  end;
  Names:=ReadTeXGroup(Source,P,'{','}',Command<>'bibliography',@Closed); Result:=Closed;
end;
function NextBibDirective(const Source:string; var P:Integer; out Item:TBibDirective):Boolean;
var Q:Integer; Closed:Boolean;
begin
  while NextTeXCommand(Source,P,Item.Name,@Item.First) do begin
    case Item.Name of
      'printbibliography','printbibliogrphy':begin
        Q:=P; SkipTeXSpace(Source,Q); Item.Value:='';
        if Copy(Source,Q,1)='[' then begin
          P:=Q; Item.Value:=ReadTeXGroup(Source,P,'[',']',False,@Closed);
          if not Closed then Exit(False);
        end;
      end;
      'bibliographystyle':begin
        Item.Value:=ReadTeXGroup(Source,P,'{','}',False,@Closed); if not Closed then Continue;
      end;
      else if not ResourceNames(Source,Item.Name,P,Item.Value) then Continue;
    end;
    Item.After:=P; Exit(True);
  end;
  Result:=False;
end;
procedure AddResourceFiles(const Names,Directory:string; Classic,Resolve:Boolean; Files:TStrings);
var Path:string; Q:Integer;
begin
  Q:=1;
  while Q<=Length(Names) do begin
    if Classic then Path:=NextTeXListItem(Names,Q) else begin Path:=Trim(Names); Q:=Length(Names)+1; end;
    if Path='' then Continue;
    if (ExtractFileExt(Path)='') or (Classic and not SameText(ExtractFileExt(Path),'.bib')) then
      Path:=Path+'.bib';
    if Resolve then begin
      if (ExtractFileDrive(Path)='') and not (Path[1] in ['/','\']) then Path:=IncludeTrailingPathDelimiter(Directory)+Path;
      Path:=ExpandFileName(Path); if Files.IndexOf(Path)>=0 then Continue;
    end;
    Files.Add(Path);
  end;
end;
procedure AddBibFiles(const Resource:TBibDirective; Files:TStrings);
begin
  case Resource.Name of
    'bibliography','addbibresource','addglobalbib','addsectionbib':
      AddResourceFiles(Resource.Value,'',Resource.Name='bibliography',False,Files);
  end;
end;
function ReadBibResources(const Source,Command,Directory:string; var P:Integer; Files:TStrings):Boolean;
var Value:string;
begin
  Result:=ResourceNames(Source,Command,P,Value);
  if Result then AddResourceFiles(Value,Directory,Command='bibliography',True,Files);
end;
procedure BibliographyKeys(const Source,Directory:string; Dest:TStrings);
var P:Integer; Cmd,Key,Path,Kind,Body,Database:string; Files,Text,Seen:TStringList;
  procedure AddKey(const Value:string);
  begin
    if (Value='') or (Seen.IndexOf(Value)>=0) then Exit;
    Seen.Add(Value); Dest.Add(Value);
  end;
begin
  Dest.Clear; Files:=TStringList.Create; Text:=TStringList.Create; Seen:=TStringList.Create;
  try
    Seen.CaseSensitive:=True; Seen.Sorted:=True;
    {$IFDEF UNIX}Files.CaseSensitive:=True;{$ENDIF}
    P:=1;
    while NextTeXCommand(Source,P,Cmd) do begin
      if Cmd='bibitem' then AddKey(ReadBibItem(Source,P,Body))
      else ReadBibResources(Source,Cmd,Directory,P,Files);
    end;
    for Path in Files do if FileExists(Path) then begin
      try Text.LoadFromFile(Path); except on E:EFOpenError do Continue; on E:EReadError do Continue; end;
      Database:=Text.Text; P:=1;
      while NextBibEntry(Database,P,Kind,Key,Body) do AddKey(Key);
    end;
  finally Seen.Free; Text.Free; Files.Free; end;
end;
end.
