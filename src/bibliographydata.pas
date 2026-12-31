unit BibliographyData;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, Contnrs;
type
  TBibliographyItem=record Key,LabelText,Text:string; end;
  TBibliographyItems=array of TBibliographyItem;
  TBibliographyEntry=class
    Key,Kind:string;
    Number:Integer;
    Fields:TStringList;
    constructor Create;
    destructor Destroy; override;
    function Author:string;
    function Year:string;
  end;
  TBibliographyData=class
  private
    FEntries:TObjectList;
    FKeys,FOrder,FNumbers,FCitationOffsets,FFiles:TStringList;
    FStamp,FNumberStamp,FStyle,FCiteStyle:string;
    FEnabled,FCitationOrder,FBiblatex:Boolean;
    procedure ReadDatabase(const Source:string; Aliases:TStrings; var ExpansionLeft:Integer);
    procedure UpdateNumbers(Cited:TStrings);
    function DatabaseStamp(const Directory:string):string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Load(const Source,Directory:string; Manual:TStrings=nil);
    function ShiftCitations(const Directory:string; OldEnd,Delta:Integer):Boolean;
    function LayoutSignature:string;
    function CitationOffset(const Key:string):Integer;
    function Citation(const Keys,Command,PreNote,PostNote:string; Numbers:TStrings):string;
    function FormattedItems(const Options:string=''):TBibliographyItems;
  end;
implementation
uses SysUtils, TeXMacros, TeXBibliography, SourceBuffers;
const MaxDatabaseBytes=2*1024*1024; MaxBibliographyBytes=2*MaxDatabaseBytes;
constructor TBibliographyEntry.Create;
begin inherited; Fields:=TStringList.Create; Fields.CaseSensitive:=False; end;
destructor TBibliographyEntry.Destroy;
begin Fields.Free; inherited; end;
function Plain(const Source:string):string;
var P:Integer; Command:string;
begin
  Result:=''; P:=1;
  while P<=Length(Source) do begin
    if Source[P] in ['{','}'] then Inc(P)
    else if Source[P]='~' then begin Result:=Result+' '; Inc(P); end
    else if Source[P]='\' then begin
      Command:=ReadTeXCommand(Source,P);
      if Length(Command)=1 then Result:=Result+Command else if IsKernelLogo(Command) then Result:=Result+Command;
    end else begin Result:=Result+Source[P]; Inc(P); end;
  end;
  Result:=Trim(Result);
end;
function NextAuthor(const Value:string; var P:Integer):string;
var Start,Depth:Integer;
begin
  Start:=P; Depth:=0;
  while P<=Length(Value) do begin
    case Value[P] of
      '\':if P<Length(Value) then Inc(P);
      '{':Inc(Depth);
      '}':if Depth>0 then Dec(Depth);
      ' ',#9,#10,#13:if (Depth=0) and (P+4<=Length(Value)) and
        (Value[P+4] in [' ',#9,#10,#13]) and SameText(Copy(Value,P+1,3),'and') then Break;
    end;
    Inc(P);
  end;
  Result:=Trim(Copy(Value,Start,P-Start));
  if P<=Length(Value) then Inc(P,5);
end;
function TBibliographyEntry.Author:string;
var Value,Name,First:string; P:Integer;
begin
  Result:=''; Value:=Fields.Values['author']; if Value='' then Value:=Fields.Values['editor'];
  P:=1; First:='';
  while P<=Length(Value) do begin
    Name:=NextAuthor(Value,P);
    if Copy(Name,1,1)<>'{' then begin
      if Pos(',',Name)>0 then Name:=Copy(Name,1,Pos(',',Name)-1)
      else if LastDelimiter(' ',Name)>0 then Name:=Copy(Name,LastDelimiter(' ',Name)+1,MaxInt);
    end;
    Name:=Plain(Name);
    if First='' then begin First:=Name; Result:=Name; end
    else if P>Length(Value) then Result:=First+' and '+Name
    else Exit(First+' et al.');
  end;
  if Result='' then Result:=Plain(Fields.Values['label']); if Result='' then Result:=Key;
end;
function TBibliographyEntry.Year:string;
begin
  Result:=Fields.Values['year']; if Result='' then Result:=Copy(Fields.Values['date'],1,4);
  if Result='' then Result:='n.d.';
end;
constructor TBibliographyData.Create;
begin
  inherited; FEntries:=TObjectList.Create(True); FKeys:=TStringList.Create;
  FKeys.Sorted:=True; FKeys.CaseSensitive:=True; FOrder:=TStringList.Create; FOrder.CaseSensitive:=True; FOrder.Sorted:=True;
  FNumbers:=TStringList.Create;
  FFiles:=TStringList.Create;
  {$IFDEF UNIX}FFiles.CaseSensitive:=True;{$ENDIF}
  FCitationOffsets:=TStringList.Create; FCitationOffsets.CaseSensitive:=True;
  FCitationOffsets.UseLocale:=False; FCitationOffsets.Sorted:=True;
end;
destructor TBibliographyData.Destroy;
begin FFiles.Free; FCitationOffsets.Free; FNumbers.Free; FOrder.Free; FKeys.Free; FEntries.Free; inherited; end;
function TBibliographyData.CitationOffset(const Key:string):Integer;
begin
  Result:=FCitationOffsets.IndexOf(Key);
  if Result>=0 then Result:=PtrInt(FCitationOffsets.Objects[Result])-1;
end;
function TBibliographyData.LayoutSignature:string;
begin Result:=''; if FEnabled then Result:=FStamp+#1+FNumbers.Text; end;
function TBibliographyData.DatabaseStamp(const Directory:string):string;
var Path:string;
begin
  Result:=Directory+#0+FFiles.Text+#0+FStyle+#0+FCiteStyle;
  for Path in FFiles do Result:=Result+#0+PreviewFileStamp(Path);
  Result:=Result+IntToStr(Ord(FEnabled))+IntToStr(Ord(FBiblatex));
end;
function TBibliographyData.ShiftCitations(const Directory:string; OldEnd,Delta:Integer):Boolean;
var I,P:Integer;
begin
  Result:=not FEnabled or (FStamp=DatabaseStamp(Directory));
  if not Result or (Delta=0) then Exit;
  for I:=0 to FCitationOffsets.Count-1 do begin
    P:=PtrInt(FCitationOffsets.Objects[I]);
    if P>OldEnd then FCitationOffsets.Objects[I]:=TObject(PtrInt(P+Delta));
  end;
end;
procedure TBibliographyData.UpdateNumbers(Cited:TStrings);
var Stamp,Key:string; I:Integer; All:Boolean; E:TBibliographyEntry;
  procedure NumberEntry(Entry:TBibliographyEntry);
  begin
    Entry.Number:=FNumbers.AddObject(Entry.Key,Entry)+1;
  end;
begin
  Stamp:=IntToStr(Ord(FCitationOrder))+#0+Cited.Text;
  if Stamp=FNumberStamp then Exit;
  FNumberStamp:=Stamp; FNumbers.Clear; All:=False;
  for I:=0 to FEntries.Count-1 do TBibliographyEntry(FEntries[I]).Number:=0;
  for Key in Cited do begin
    if Key='*' then begin All:=True; Continue; end;
    I:=FKeys.IndexOf(Key); if I<0 then Continue;
    E:=TBibliographyEntry(FKeys.Objects[I]); if E.Number<>0 then Continue;
    { A negative value marks a citation awaiting bibliography order. }
    if FCitationOrder then NumberEntry(E) else E.Number:=-1;
  end;
  if FCitationOrder and not All then Exit;
  for I:=0 to FEntries.Count-1 do begin
    if FCitationOrder then E:=TBibliographyEntry(FEntries[I])
    else E:=TBibliographyEntry(FOrder.Objects[I]);
    if (E.Number<0) or (All and (E.Number=0)) then NumberEntry(E);
  end;
end;
procedure TBibliographyData.ReadDatabase(const Source:string; Aliases:TStrings; var ExpansionLeft:Integer);
var P,A,Index:Integer; Kind,Body,Key,Name,Value,Part:string; E:TBibliographyEntry;
  function Atom:string;
  var First,I:Integer; AliasValue:string;
  begin
    SkipTeXSpace(Body,P); Result:=''; if P>Length(Body) then Exit;
    if Body[P]='{' then Exit(ReadTeXGroup(Body,P,'{','}',True));
    if Body[P]='"' then begin
      Inc(P); First:=P;
      while (P<=Length(Body)) and (Body[P]<>'"') do begin
        if Body[P]='{' then begin ReadTeXGroup(Body,P,'{','}',True); Continue; end;
        if (Body[P]='\') and (P<Length(Body)) then Inc(P); Inc(P);
      end;
      Result:=Copy(Body,First,P-First); if P<=Length(Body) then Inc(P); Exit;
    end;
    First:=P; while (P<=Length(Body)) and not (Body[P] in [',','#',#10,#13]) do Inc(P);
    Result:=Trim(Copy(Body,First,P-First));
    if (Result<>'') and not (Result[1] in ['0'..'9']) then begin
      I:=Aliases.IndexOfName(Result);
      if (I>=0) and (ExpansionLeft>0) then begin
        AliasValue:=Aliases.ValueFromIndex[I];
        if Length(AliasValue)<=ExpansionLeft then begin
          Dec(ExpansionLeft,Length(AliasValue)); Result:=AliasValue;
        end;
      end;
    end;
  end;
begin
  Index:=1;
  while NextBibEntry(Source,Index,Kind,Key,Body) do begin
    E:=nil; P:=1;
    if Kind<>'string' then begin
      if FKeys.IndexOf(Key)>=0 then Continue;
      E:=TBibliographyEntry.Create; E.Key:=Key; E.Kind:=Kind; P:=Pos(',',Body)+1;
      FEntries.Add(E); FKeys.AddObject(Key,E);
    end;
    while P<=Length(Body) do begin
      SkipTeXSpace(Body,P); if (P<=Length(Body)) and (Body[P]=',') then begin Inc(P); Continue; end;
      A:=P; while (P<=Length(Body)) and (Body[P] in ['a'..'z','A'..'Z','0'..'9','_','-']) do Inc(P);
      Name:=LowerCase(Copy(Body,A,P-A)); SkipTeXSpace(Body,P);
      if (Name='') or (Copy(Body,P,1)<>'=') then begin Inc(P); Continue; end;
      Inc(P); Value:=Atom; SkipTeXSpace(Body,P);
      while Copy(Body,P,1)='#' do begin
        Inc(P); Part:=Atom; Value:=Value+Part; SkipTeXSpace(Body,P);
      end;
      if E=nil then Aliases.Values[Name]:=Value else E.Fields.Values[Name]:=Value;
    end;
    if E=nil then Continue;
    FOrder.AddObject(LowerCase(E.Author+#9+E.Year+#9+E.Fields.Values['title'])+#1+Key,E);
    if FEntries.Count>=10000 then Exit;
  end;
end;
procedure TBibliographyData.Load(const Source,Directory:string; Manual:TStrings);
var Lines,Cited:TStringList; P,Q,I,ExpansionLeft,ItemNumber:Integer; Command,Name,Options,Path,Stamp,Key,Database:string;
    Settings:TBibSettings; Stream:TFileStream; BytesRead:Int64;
begin
  FFiles.Clear; Lines:=TStringList.Create; Cited:=TStringList.Create;
  try
    P:=1; FEnabled:=False; FBiblatex:=False; FStyle:='numeric'; FCiteStyle:=''; FCitationOrder:=False; ItemNumber:=0;
    if Manual<>nil then Manual.Clear;
    FCitationOffsets.Clear;
    if (Pos('biblatex',Source)=0) and (Pos('\bibliography',Source)=0) and
       ((Manual=nil) or (Pos('\bibitem',Source)=0)) then P:=Length(Source)+1;
    while NextTeXCommand(Source,P,Command,@Q) do begin
      if IsPackageCommand(Command) then begin
        ReadPackageDeclaration(Source,P,Options,Name);
        if TeXListContains(Name,'biblatex') then begin
          FEnabled:=True; FBiblatex:=True;
          Settings:=BibSettings(Options);
          FStyle:=Settings.Style; FCiteStyle:=Settings.Citation;
          FCitationOrder:=(Settings.Sorting='none') or ((Settings.Sorting='') and (FStyle='ieee'));
        end;
      end else if ReadBibResources(Source,Command,Directory,P,FFiles) then begin
        if Command='bibliography' then FEnabled:=True;
      end else if Command='bibliographystyle' then begin
        FStyle:=ReadTeXGroup(Source,P,'{','}');
        FCitationOrder:=(FStyle='unsrt') or (FStyle='unsrtnat') or (FStyle='ieeetr');
      end else if (Command='begin') and (ItemNumber>0) then begin
        I:=P; if ReadTeXGroup(Source,I,'{','}')='thebibliography' then ItemNumber:=0;
      end else if (Command='bibitem') and (Manual<>nil) then begin
        Key:=ReadBibItem(Source,P,Options,@ItemNumber);
        if Key<>'' then Manual.Values[Key]:=Options;
      end else if IsCitationCommand(Command) then begin
        if Copy(Source,P,1)='*' then Inc(P); SkipTeXSpace(Source,P);
        while Copy(Source,P,1)='[' do begin ReadTeXGroup(Source,P,'[',']'); SkipTeXSpace(Source,P); end;
        Lines.StrictDelimiter:=True; Lines.Delimiter:=','; Lines.DelimitedText:=ReadTeXGroup(Source,P,'{','}');
        for Key in Lines do begin
          Name:=Trim(Key); if Name='' then Continue;
          Cited.Add(Name);
          if (Command<>'nocite') and (FCitationOffsets.IndexOf(Name)<0) then
            FCitationOffsets.AddObject(Name,TObject(PtrInt(Q)));
        end;
      end;
    end;
    if FCiteStyle='' then FCiteStyle:=FStyle;
    Stamp:=DatabaseStamp(Directory);
    if Stamp=FStamp then begin UpdateNumbers(Cited); Exit; end;
    FStamp:=Stamp; FNumberStamp:=''; FKeys.Clear; FNumbers.Clear; FOrder.Clear; FEntries.Clear;
    if not FEnabled then Exit;
    Lines.Clear; BytesRead:=0; ExpansionLeft:=MaxBibliographyBytes;
    for Path in FFiles do if FileExists(Path) then begin
      if (FEntries.Count>=10000) or (BytesRead>=MaxBibliographyBytes) then Break;
      try
        Stream:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
        try if (Stream.Size<=MaxDatabaseBytes) and (BytesRead+Stream.Size<=MaxBibliographyBytes) then begin
          SetLength(Database,Stream.Size); Inc(BytesRead,Length(Database));
          if Database<>'' then Stream.ReadBuffer(Database[1],Length(Database));
          ReadDatabase(Database,Lines,ExpansionLeft);
        end;
        finally Stream.Free; end;
      except on E:EFOpenError do FStamp:=''; on E:EReadError do FStamp:=''; end;
    end;
    UpdateNumbers(Cited);
  finally Cited.Free; Lines.Free; end;
end;
function TBibliographyData.FormattedItems(const Options:string):TBibliographyItems;
type TFilter=record Field,Value:string; Exclude:Boolean; end;
var I,N,P:Integer; Key,Value:string; Filters:array of TFilter; E:TBibliographyEntry; Text,Authors,Year,Style,Title,Part:string; Inverted,Initials:Boolean;
  function Matches:Boolean;
  var Filter:TFilter; Found:Boolean;
  begin
    for Filter in Filters do begin
      case Filter.Field of
        'type':Found:=E.Kind=Filter.Value;
        'subtype':Found:=E.Fields.Values['entrysubtype']=Filter.Value;
        else Found:=TeXListContains(E.Fields.Values['keywords'],Filter.Value);
      end;
      if Found=Filter.Exclude then Exit(False);
    end;
    Result:=True;
  end;
  procedure Append(const Value,Separator:string);
  begin if Value='' then Exit; if Text<>'' then Text:=Text+Separator; Text:=Text+Value; end;
  function FullAuthors(const Value:string):string;
  var P,R,J:Integer; Name,Given,Surname,Short:string;
  begin
    Result:=''; P:=1;
    repeat
      Name:=NextAuthor(Value,P);
      if Copy(Name,1,1)<>'{' then begin
        R:=Pos(',',Name);
        if R>0 then begin Given:=Trim(Copy(Name,R+1,MaxInt)); Surname:=Trim(Copy(Name,1,R-1)); end
        else begin R:=LastDelimiter(' ',Name); Given:=Trim(Copy(Name,1,R-1)); Surname:=Copy(Name,R+1,MaxInt); end;
        if Initials and (Pos('\',Given)=0) then begin
          Short:=''; J:=1;
          while J<=Length(Given) do begin
            if not (Given[J] in [' ','.','-']) then begin
              if Short<>'' then Short:=Short+' ';
              R:=J+1; while (R<=Length(Given)) and ((Ord(Given[R]) and $C0)=$80) do Inc(R);
              Short:=Short+Copy(Given,J,R-J)+'.';
              while (J<=Length(Given)) and not (Given[J] in [' ','-']) do Inc(J);
            end else Inc(J);
          end;
          Given:=Short;
        end;
        if Inverted then begin Name:=Surname; if Given<>'' then Name:=Name+', '+Given; end
        else Name:=Trim(Given+' '+Surname);
      end;
      if Result<>'' then begin
        if P>Length(Value) then begin if Style='apa' then Result:=Result+' \& ' else Result:=Result+' and '; end
        else Result:=Result+', ';
      end;
      Result:=Result+Name;
    until P>Length(Value);
  end;
begin
  Result:=nil; if not FEnabled then Exit;
  Filters:=nil; P:=1;
  while P<=Length(Options) do if SplitTeXOption(NextTeXListItem(Options,P),Key,Value) then begin
    case Key of
      'type','subtype','keyword','nottype','notsubtype','notkeyword':;
      else Continue;
    end;
    N:=Length(Filters); SetLength(Filters,N+1);
    Filters[N].Exclude:=Copy(Key,1,3)='not';
    if Filters[N].Exclude then Delete(Key,1,3);
    Filters[N].Field:=Key; Filters[N].Value:=Value;
  end;
  N:=0; SetLength(Result,FNumbers.Count);
  Style:=LowerCase(FStyle); Inverted:=FBiblatex or (Style='apa');
  Initials:=(Style='apa') or (Style='abbrv') or (Style='abbrvnat') or (Style='ieee') or (Style='ieeetr');
  for I:=0 to FNumbers.Count-1 do begin
    E:=TBibliographyEntry(FNumbers.Objects[I]); if (Filters<>nil) and not Matches then Continue;
    Authors:=FullAuthors(E.Fields.Values['author']);
    if Authors='' then Authors:=FullAuthors(E.Fields.Values['editor']);
    Title:=E.Fields.Values['title']; Year:=E.Year; Text:='';
    if (Pos('authoryear',Style)>0) or (Style='apa') then begin
      Append(Authors,''); Append('('+Year+').',' ');
      if Title<>'' then Append('\textit{'+Title+'}.',' ');
    end else begin
      Append(Authors,'');
      if (E.Kind='book') or (E.Kind='manual') or (E.Kind='thesis') then Title:='\textit{'+Title+'}';
      Append(Title,'. ');
    end;
    Part:=E.Fields.Values['journal']; if Part='' then Part:=E.Fields.Values['journaltitle'];
    if Part='' then Part:=E.Fields.Values['booktitle'];
    if Part<>'' then begin
      Append('\textit{'+Part+'}', '. '); Part:=E.Fields.Values['volume'];
      if E.Fields.Values['number']<>'' then Part:=Part+'('+E.Fields.Values['number']+')';
      if E.Fields.Values['pages']<>'' then Part:=Part+':'+E.Fields.Values['pages']; Append(Part,', ');
    end;
    Part:=E.Fields.Values['publisher']; if Part='' then Part:=E.Fields.Values['institution']; Append(Part,'. ');
    if E.Fields.Values['edition']<>'' then Append(E.Fields.Values['edition']+' edition',', ');
    if (Pos('authoryear',Style)=0) and (Style<>'apa') then Append(Year,', ');
    if (Text<>'') and (Text[Length(Text)]<>'.') then Text:=Text+'.';
    Part:=E.Fields.Values['note'];
    if Part<>'' then begin
      Append(Part,' '); if Text[Length(Text)]<>'.' then Text:=Text+'.';
    end;
    Part:=E.Fields.Values['doi'];
    if Part<>'' then Append('\href{https://doi.org/'+Part+'}{doi: '+Part+'}', ' ');
    Part:=E.Fields.Values['url']; if Part<>'' then Append('\url{'+Part+'}', ' ');
    Result[N].Key:=E.Key; Result[N].Text:=Text;
    if (Pos('authoryear',Style)=0) and (Style<>'apa') then Result[N].LabelText:='['+IntToStr(E.Number)+']';
    Inc(N);
  end;
  SetLength(Result,N);
end;
function TBibliographyData.Citation(const Keys,Command,PreNote,PostNote:string; Numbers:TStrings):string;
var List:TStringList; I,J:Integer; E:TBibliographyEntry; Key,Value,Author,Year,Prefix,Style,Note:string;
    AuthorYear,Parenthetical:Boolean;
begin
  Result:=''; if not FEnabled then Exit;
  List:=TStringList.Create;
  try
    List.Delimiter:=','; List.StrictDelimiter:=True; List.DelimitedText:=Keys;
    Style:=LowerCase(FCiteStyle); AuthorYear:=(Pos('authoryear',Style)>0) or (Style='apa') or (Pos('chicago',Style)>0);
    Parenthetical:=(Command='parencite') or (Command='autocite') or (Command='smartcite') or (Command='citep');
    Prefix:='';
    for I:=0 to List.Count-1 do begin
      Key:=Trim(List[I]); J:=FKeys.IndexOf(Key); E:=nil; if J>=0 then E:=TBibliographyEntry(FKeys.Objects[J]);
      Author:=Key; Year:='?'; if E<>nil then begin Author:=E.Author; Year:=E.Year; end;
      if Prefix='' then Prefix:=Author;
      Value:=Key;
      if AuthorYear then begin Value:=Author+' '+Year; if Command='textcite' then Value:=Author+' ('+Year+')'; end
      else begin
        Value:='';
        if (E<>nil) and (E.Number>0) then Value:=IntToStr(E.Number)
        else if Numbers<>nil then Value:=Numbers.Values[Key];
        if Value='' then Value:='?';
      end;
      case Command of 'citeauthor':Value:=Author; 'citeyear','citeyearpar':Value:=Year; end;
      if Result<>'' then begin if AuthorYear then Result:=Result+'; ' else Result:=Result+', '; end;
      Result:=Result+Value;
    end;
    if PreNote<>'' then Result:=PreNote+' '+Result;
    Note:=PostNote; if Note<>'' then begin
      if Note[1] in ['0'..'9'] then Note:='p. '+Note; Result:=Result+', '+Note;
    end;
    if (Command='citeauthor') or (Command='citeyear') or (Command='citenum') then Exit;
    if Command='citeyearpar' then begin Result:='('+Result+')'; Exit; end;
    if AuthorYear then begin if Parenthetical then Result:='('+Result+')'; end
    else begin Result:='['+Result+']'; if Command='textcite' then Result:=Prefix+' '+Result; end;
  finally List.Free; end;
end;
end.
