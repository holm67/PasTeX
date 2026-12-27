unit TeXContext;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, Contnrs, TeXDocument, TeXMacros, TeXStyles, TeXBibliography, BibliographyData, TeXSectioning, NativePagination, MathSpacing;
type
  TTheoremInfo=class
    Name,Title,Style,Counter,Within:string;
    Starred:Boolean;
  end;
  TContextMark=class
    Offset,Row:Integer;
    Number,Title,Labels,Note,Counter:string;
    BareTag:Boolean;
  end;
  TContextLabel=class
    Number,Title,Kind,Caption:string;
    Offset:Integer;
  end;
  TSourcePage=NativePagination.TSourcePage;
  TSourcePages=NativePagination.TSourcePages;
  TTeXContext=class
  private
    FTheorems,FLabels,FAliases,FCitations:TStringList;
    FReferenceNames:TStringList;
    FBibliographyData:TBibliographyData;
    FMarks:TObjectList;
    FStyles,FBaseStyles,FParagraphStyles:TTeXStyles;
    FStyleDeclarations:string;
    FBaseRegistry,FPreviewRegistry:TMacroRegistry;
    FPreviewPrefix:string;
    FCounterRegistry:TMacroRegistry;
    FStyleSource,FStyleDirectory,FStyleEngine:string;
    FLoadedSource,FActiveSource,FLoadedDirectory,FLoadedEngine:string;
    FLayoutKey:string;
    FLayoutRevision:QWord;
    FLuaScriptSpace:Integer;
    FScanOffset:Integer;
    FSourcePages:TSourcePages;
    FPageCount:Integer;
    FPageRevision:QWord;
    FSections,FInitialSections:TSectionState;
    FInitialAlignment:TParagraphAlignmentState;
    FInitialAlignmentKey:QWord;
    FAlignmentEventCount:Integer;
    FAlignmentEvents:array of record Offset:Integer; Alignment:TParagraphAlignmentState; Key:QWord; end;
    FHeadingBodyCount:Integer;
    FHeadingBodies:array of record First,Last:Integer; end;
    FInitialTopSkip:Double;
    FTopSkipEventCount:Integer;
    FTopSkipEvents:array of record Offset:Integer; Points:Double; end;
    FCounterEventCount:Integer;
    FInitialCounters:TDocumentCounterValues;
    FCounterEvents:array of record Offset:Integer; Values:TDocumentCounterValues; Sections:TSectionState; end;
    FPageNumbers:array of record Offset,Value:Integer; Style:string; Relative:Boolean; end;
    FCleverCapitalise,FCleverNoAbbrev:Boolean;
    procedure InitializeScriptSpace(const Text:string; HeaderLength:Integer);
    function AlignmentEventAt(Offset:Integer):Integer;
    function HeadingSuppressesIndent(Offset:Integer):Boolean;
    function TopSkipEventAt(Offset:Integer):Integer;
    procedure LoadContext(Source:string; const Directory,Engine:string; Document:TTeXDocument);
    function LayoutKey(const Declarations:string):string;
    procedure RecordCounters;
    function CounterEventBefore(Offset:Integer):Integer;
    procedure UpdateCounter(const Name:string; Operation:TTeXIntegerOperation; const Operand:string='');
    function CounterNumber(const Name,Within:string; DefaultChapter:Boolean; Depth:Integer=0):string;
    function Advance(const Name,Within:string; DefaultChapter:Boolean=False):string;
    function FindLabel(const Key:string):TContextLabel;
    procedure DefineLabel(const Key,Number,Title,Kind,Caption:string; Offset:Integer);
  public
    GeneratedBibliography:string;
    NativePageLayout,DeferNativePages:Boolean;
    NativePageWidth,NativePageFontSize:Integer;
    NativePageEm:Double;
    NativePageEngine:string;
    NativePageMeasurements,NativePageJob:TObject;
    constructor Create;
    destructor Destroy; override;
    procedure Load(const Source:string; const Directory:string=''; const Engine:string='pdflatex'); overload;
    procedure Load(Document:TTeXDocument; const Directory:string=''; const Engine:string='pdflatex'); overload;
    property Source:string read FLoadedSource;
    property ActiveSource:string read FActiveSource;
    property StylePreamble:string read FStyleSource;
    property Styles:TTeXStyles read FStyles;
    function ParagraphStyles(const Preamble,Declarations,Directory,Engine:string):TTeXStyles;
    procedure LoadPreviewRegistry(Target:TMacroRegistry; const Prefix,Directory,Engine:string);
    property LayoutRevision:QWord read FLayoutRevision;
    property LuaScriptSpace:Integer read FLuaScriptSpace;
    property Bibliography:TBibliographyData read FBibliographyData;
    property PageRevision:QWord read FPageRevision;
    procedure SetNativePages(const Pages:TSourcePages; PageCount:Integer=0);
    function NativePage(Offset:Integer):string;
    function NativePageNumber(Offset:Integer; Page:Integer=0):string;
    procedure Invalidate;
    function CounterBefore(const Name:string; Offset:Integer):Integer;
    function SectionStateBefore(Offset:Integer):TSectionState;
    function ParagraphAlignmentAt(Offset:Integer):TParagraphAlignmentState;
    function ParagraphAlignmentKeyAt(Offset:Integer):QWord;
    function PageTopSkipAt(Offset:Integer):Double;
    function PageTopSkipChanges(First,After:Integer):Boolean;
    property TopSkipEventCount:Integer read FTopSkipEventCount;
    function AppendixBefore(Offset:Integer):Boolean;
    function Theorem(const Name:string):TTheoremInfo;
    function Mark(Offset:Integer; Row:Integer=0):TContextMark;
    function Reference(const Key:string; WithName:Boolean=False):string;
    function ReferenceText(const Keys,Command:string):string;
    function Citation(const Keys,Note:string):string;
    function CitationText(const Item:TCitationSource):string;
    procedure LabelNames(Dest:TStrings);
    procedure TheoremNames(Dest:TStrings);
  end;
implementation
uses Math, SHA1, TeXDimensions, BeamerModel, TeXTextStyle, TeXDocumentMetrics, MathModel;
const ReferenceDash:UTF8String='–';
procedure TTeXContext.SetNativePages(const Pages:TSourcePages; PageCount:Integer);
var I:Integer; Same:Boolean;
begin
  if PageCount=0 then for I:=0 to High(Pages) do PageCount:=Max(PageCount,Pages[I].Page);
  Same:=(PageCount=FPageCount) and (Length(Pages)=Length(FSourcePages));
  if Same then for I:=0 to High(Pages) do if (Pages[I].Offset<>FSourcePages[I].Offset) or (Pages[I].Page<>FSourcePages[I].Page) then begin Same:=False; Break; end;
  if Same then Exit;
  FPageCount:=PageCount; FSourcePages:=Copy(Pages); Inc(FPageRevision);
end;
function TTeXContext.NativePage(Offset:Integer):string;
var L,R,M:Integer;
begin
  Result:=''; if Length(FSourcePages)=0 then Exit;
  L:=0; R:=Length(FSourcePages);
  while L<R do begin M:=L+(R-L) div 2; if FSourcePages[M].Offset<=Offset then L:=M+1 else R:=M; end;
  if L>0 then Result:=IntToStr(FSourcePages[L-1].Page);
end;
function TTeXContext.NativePageNumber(Offset:Integer; Page:Integer):string;
var Start,Base,I,AtPage:Integer; Style:string;
begin
  if Page=0 then begin
    Result:=NativePage(Offset); if Result='' then Exit;
    Page:=StrToIntDef(Result,1);
  end;
  Base:=1; Start:=1; Style:='arabic';
  for I:=0 to High(FPageNumbers) do begin
    if FPageNumbers[I].Offset>Offset then Break;
    AtPage:=StrToIntDef(NativePage(FPageNumbers[I].Offset),1);
    if FPageNumbers[I].Relative then Base:=EnsureRange(Int64(Base)+AtPage-Start+FPageNumbers[I].Value,Low(Integer),High(Integer))
    else Base:=FPageNumbers[I].Value;
    if FPageNumbers[I].Style<>'' then Style:=FPageNumbers[I].Style;
    Start:=AtPage;
  end;
  if Style='gobble' then Exit('');
  Result:=FormatTeXCounter(EnsureRange(Int64(Page)-Start+Base,Low(Integer),High(Integer)),Style);
end;
procedure TTeXContext.RecordCounters;
var I,N:Integer; Values:TDocumentCounterValues; Same:Boolean;
begin
  Values:=FCounterRegistry.DocumentCounterValues; N:=FCounterEventCount; Same:=N>0;
  if Same then begin
    Same:=(FCounterEvents[N-1].Sections.NumberDepth=FSections.NumberDepth) and
      (FCounterEvents[N-1].Sections.MainMatter=FSections.MainMatter) and
      (FCounterEvents[N-1].Sections.Appendix=FSections.Appendix);
    for I:=0 to High(SectionNames) do Same:=Same and (FCounterEvents[N-1].Sections.Values[I]=FSections.Values[I]);
    Same:=Same and CompareMem(@Values,@FCounterEvents[N-1].Values,SizeOf(Values));
  end;
  if Same then Exit;
  if N=Length(FCounterEvents) then SetLength(FCounterEvents,Max(32,N*2));
  Inc(FCounterEventCount); FCounterEvents[N].Offset:=FScanOffset;
  FCounterEvents[N].Sections:=FSections;
  FCounterEvents[N].Values:=Values;
end;
function TTeXContext.CounterEventBefore(Offset:Integer):Integer;
var First,Last,Middle:Integer;
begin
  { Load scans source forwards, including equation endings. Definitions and
    imported styles do not insert events from another source. Find the last
    event strictly before the paragraph, preserving exact-boundary behavior. }
  First:=0; Last:=FCounterEventCount;
  while First<Last do begin
    Middle:=First+(Last-First) div 2;
    if FCounterEvents[Middle].Offset<Offset then First:=Middle+1 else Last:=Middle;
  end;
  Result:=First-1;
end;
function TTeXContext.AppendixBefore(Offset:Integer):Boolean;
begin Result:=SectionStateBefore(Offset).Appendix; end;
function TTeXContext.SectionStateBefore(Offset:Integer):TSectionState;
var I:Integer;
begin
  I:=CounterEventBefore(Offset); Result:=FInitialSections;
  if I>=0 then Result:=FCounterEvents[I].Sections;
end;
function TTeXContext.AlignmentEventAt(Offset:Integer):Integer;
var L,R,M:Integer;
begin
  L:=0; R:=FAlignmentEventCount;
  while L<R do begin
    M:=L+(R-L) div 2;
    if FAlignmentEvents[M].Offset<=Offset then L:=M+1 else R:=M;
  end;
  Result:=L-1;
end;
function TTeXContext.HeadingSuppressesIndent(Offset:Integer):Boolean;
var L,R,M:Integer;
begin
  L:=0; R:=FHeadingBodyCount;
  while L<R do begin
    M:=L+(R-L) div 2;
    if FHeadingBodies[M].First<=Offset then L:=M+1 else R:=M;
  end;
  Result:=(L>0) and (Offset<=FHeadingBodies[L-1].Last);
end;
function TTeXContext.ParagraphAlignmentAt(Offset:Integer):TParagraphAlignmentState;
var I:Integer;
begin
  I:=AlignmentEventAt(Offset);
  if I<0 then Result:=FInitialAlignment else Result:=FAlignmentEvents[I].Alignment;
  Result.SuppressIndent:=HeadingSuppressesIndent(Offset);
end;
function TTeXContext.ParagraphAlignmentKeyAt(Offset:Integer):QWord;
var I:Integer;
begin
  I:=AlignmentEventAt(Offset);
  if I<0 then Result:=FInitialAlignmentKey else Result:=FAlignmentEvents[I].Key;
  if HeadingSuppressesIndent(Offset) then Result:=Result xor QWord($8000000000000000);
end;
function TTeXContext.TopSkipEventAt(Offset:Integer):Integer;
var L,R,M:Integer;
begin
  L:=0; R:=FTopSkipEventCount;
  while L<R do begin
    M:=L+(R-L) div 2;
    if FTopSkipEvents[M].Offset<=Offset then L:=M+1 else R:=M;
  end;
  Result:=L-1;
end;
function TTeXContext.PageTopSkipAt(Offset:Integer):Double;
var I:Integer;
begin
  I:=TopSkipEventAt(Offset);
  if I<0 then Result:=FInitialTopSkip else Result:=FTopSkipEvents[I].Points;
end;
function TTeXContext.PageTopSkipChanges(First,After:Integer):Boolean;
begin
  Result:=(FTopSkipEventCount>0) and (TopSkipEventAt(After)>TopSkipEventAt(First));
end;
function TTeXContext.CounterBefore(const Name:string; Offset:Integer):Integer;
var I,J:Integer; Sections:TSectionState;
begin
  J:=SectionIndex(Name);
  if J>=0 then begin Sections:=SectionStateBefore(Offset); Exit(Sections.Values[J]); end;
  J:=DocumentCounterIndex(Name); if J<0 then Exit(0);
  I:=CounterEventBefore(Offset);
  if I>=0 then Result:=FCounterEvents[I].Values[J] else Result:=FInitialCounters[J];
end;
constructor TTeXContext.Create;
begin
  FInitialTopSkip:=10;
  FInitialAlignment:=DefaultParagraphAlignment;
  FInitialAlignmentKey:=ParagraphAlignmentKey(FInitialAlignment);
  FAliases:=TStringList.Create; FTheorems:=TStringList.Create;
  FLabels:=TStringList.Create; FMarks:=TObjectList.Create(True); FCitations:=TStringList.Create;
  FLabels.CaseSensitive:=True; FLabels.UseLocale:=False; FLabels.Sorted:=True; FLabels.OwnsObjects:=True;
  FCitations.CaseSensitive:=True;
  FReferenceNames:=TStringList.Create;
  FBibliographyData:=TBibliographyData.Create;
  FStyles:=TTeXStyles.Create; FBaseStyles:=TTeXStyles.Create;
end;
destructor TTeXContext.Destroy;
var I:Integer;
begin
  NativePageJob.Free;
  for I:=0 to FTheorems.Count-1 do FTheorems.Objects[I].Free;
  FBaseRegistry.Free; FPreviewRegistry.Free;
  FParagraphStyles.Free; FStyles.Free; FBaseStyles.Free;
  NativePageMeasurements.Free;
  FReferenceNames.Free;
  FBibliographyData.Free;
  FCitations.Free; FAliases.Free; FTheorems.Free; FLabels.Free; FMarks.Free; inherited Destroy;
end;
procedure TTeXContext.Invalidate;
begin
  FPreviewPrefix:=''; FreeAndNil(FPreviewRegistry);
  FLoadedSource:=''; FActiveSource:=''; FStyleSource:=''; NativePageWidth:=0;
  FreeAndNil(NativePageJob); FreeAndNil(NativePageMeasurements); Inc(FLayoutRevision);
end;
procedure TTeXContext.LoadPreviewRegistry(Target:TMacroRegistry; const Prefix,Directory,Engine:string);
var N:Integer;
begin
  N:=Length(FStyleSource);
  if (Directory<>FStyleDirectory) or (Engine<>FStyleEngine) or (N=0) or
     (Copy(Prefix,1,N)<>FStyleSource) then begin
    Target.Load(Prefix,Directory,Engine); Exit;
  end;
  { Adjacent cards usually share the same counters and declarations.
    Retain one short prefix and share the underlying definition table. }
  if (FPreviewRegistry<>nil) and (FPreviewPrefix=Prefix) then begin
    Target.Assign(FPreviewRegistry); Exit;
  end;
  Target.Assign(FBaseRegistry);
  Target.ApplyBody(Prefix,Directory,N);
  if Length(Prefix)<=65536 then begin
    if FPreviewRegistry=nil then FPreviewRegistry:=TMacroRegistry.Create;
    FPreviewRegistry.Assign(Target); FPreviewPrefix:=Prefix;
  end;
end;
function TTeXContext.ParagraphStyles(const Preamble,Declarations,Directory,Engine:string):TTeXStyles;
begin
  if (FStyleSource='') or (FStyleDirectory<>Directory) or (FStyleEngine<>Engine) or
     (Length(Preamble)<>Length(FStyleSource)) or ((Preamble<>FStyleSource) and
     (Copy(FLoadedSource,1,Length(Preamble))<>Preamble)) then Exit(nil);
  if Declarations='' then Exit(FBaseStyles);
  { Adjacent paragraphs share the preamble and usually the same local
    declarations. Replay only those declarations, never later body styles. }
  if FParagraphStyles=nil then FParagraphStyles:=TTeXStyles.Create;
  if FStyleDeclarations<>Declarations then begin
    FStyleDeclarations:='';
    FParagraphStyles.Assign(FBaseStyles,True);
    FParagraphStyles.Apply(Declarations,True);
    FStyleDeclarations:=Declarations;
  end;
  Result:=FParagraphStyles;
end;
function TTeXContext.Citation(const Keys,Note:string):string;
var Names:TStringList; I:Integer; Value:string;
begin
  Result:=''; Names:=TStringList.Create;
  try
    Names.Delimiter:=','; Names.StrictDelimiter:=True; Names.DelimitedText:=Keys;
    for I:=0 to Names.Count-1 do begin
      Value:=FCitations.Values[Trim(Names[I])]; if Value='' then Value:=Trim(Names[I]);
      if Result<>'' then Result:=Result+', '; Result:=Result+Value;
    end;
    if Note<>'' then begin if Result<>'' then Result:=Result+', '; Result:=Result+Note; end;
    Result:='['+Result+']';
  finally Names.Free; end;
end;
function TTeXContext.CitationText(const Item:TCitationSource):string;
begin
  Result:=FBibliographyData.Citation(Item.Keys,Item.Command,Item.PreNote,Item.PostNote,FCitations);
  if Result='' then begin Result:=Citation(Item.Keys,Item.PostNote); if Item.PreNote<>'' then Result:=Item.PreNote+' '+Result; end;
end;
function TTeXContext.Theorem(const Name:string):TTheoremInfo;
var I:Integer;
begin Result:=nil; I:=FTheorems.IndexOf(Name); if I>=0 then Result:=TTheoremInfo(FTheorems.Objects[I]); end;
function CompareContextMarks(A,B:Pointer):Integer;
var Left,Right:TContextMark;
begin
  Left:=TContextMark(A); Right:=TContextMark(B);
  if Left.Offset<Right.Offset then Exit(-1);
  if Left.Offset>Right.Offset then Exit(1);
  if Left.Row<Right.Row then Exit(-1);
  Result:=Ord(Left.Row>Right.Row);
end;
function TTeXContext.Mark(Offset:Integer; Row:Integer):TContextMark;
var First,Last,Middle:Integer; Item:TContextMark;
begin
  Result:=nil; First:=0; Last:=FMarks.Count;
  while First<Last do begin
    Middle:=First+(Last-First) div 2; Item:=TContextMark(FMarks[Middle]);
    if (Item.Offset<Offset) or ((Item.Offset=Offset) and (Item.Row<Row)) then First:=Middle+1
    else Last:=Middle;
  end;
  if First<FMarks.Count then begin
    Item:=TContextMark(FMarks[First]);
    if (Item.Offset=Offset) and (Item.Row=Row) then Result:=Item;
  end;
end;
function TTeXContext.Reference(const Key:string; WithName:Boolean):string;
var Item:TContextLabel;
begin
  Item:=FindLabel(Key); Result:='??'; if Item=nil then Exit;
  if Item.Number<>'' then Result:=Item.Number;
  if WithName and (Item.Title<>'') then Result:=Item.Title+' '+Result;
end;
function TTeXContext.FindLabel(const Key:string):TContextLabel;
var I:Integer;
begin
  Result:=nil; if FLabels.Find(Key,I) then Result:=TContextLabel(FLabels.Objects[I]);
end;
procedure TTeXContext.DefineLabel(const Key,Number,Title,Kind,Caption:string; Offset:Integer);
var Item:TContextLabel;
begin
  if Key='' then Exit; Item:=FindLabel(Key);
  if Item=nil then begin Item:=TContextLabel.Create; FLabels.AddObject(Key,Item); end;
  Item.Number:=Number; Item.Title:=Title; Item.Kind:=Kind; Item.Caption:=ReferenceTitle(Caption); Item.Offset:=Offset;
end;
function TTeXContext.ReferenceText(const Keys,Command:string):string;
var Parts,Types,Numbers:TStringList; I,J,Finish:Integer; Kind,Caption,Group,Value,Plural,Prefix:string;
    Capital,Range,NameOnly,PageRefs:Boolean; Item:TContextLabel;
  function PageNumber(Item:TContextLabel; const Key:string):string;
  begin
    Result:='??';
    if Item<>nil then begin
      if NativePage(Item.Offset)<>'' then Result:=NativePageNumber(Item.Offset);
    end else if (Key='LastPage') and (FPageCount>0) and (FCounterRegistry<>nil) and
      (FCounterRegistry.HasImport('lastpage.sty') or FCounterRegistry.HasImport('pageslts.sty')) then
      Result:=NativePageNumber(Length(FLoadedSource),FPageCount);
  end;
  function Number(Index:Integer):string;
  begin
    Result:=Numbers[Index]; if Result='' then Result:='??';
    if Kind='equation' then Result:='('+Result+')';
  end;
  function Consecutive(const A,B:string):Boolean;
  var P,Q,Left,Right:Integer;
  begin
    P:=LastDelimiter('.',A); Q:=LastDelimiter('.',B);
    Result:=(Copy(A,1,P)=Copy(B,1,Q)) and TryStrToInt(Copy(A,P+1,MaxInt),Left) and
      TryStrToInt(Copy(B,Q+1,MaxInt),Right) and (Int64(Right)=Int64(Left)+1);
  end;
begin
  if Command='eqref' then Exit('('+Reference(Keys)+')');
  if Command='autoref' then Exit(Reference(Keys,True));
  if Command='nameref' then begin
    Item:=FindLabel(Keys); Result:='??'; if (Item<>nil) and (Item.Caption<>'') then Result:=Item.Caption; Exit;
  end;
  if Command='pageref' then begin
    Exit(PageNumber(FindLabel(Keys),Keys));
  end;
  if (Command='ref') or (Command='vref') then Exit(Reference(Keys));
  PageRefs:=IsPageReference(Command);
  Capital:=(Command='Cref') or (Command='Crefrange') or (Command='nameCref') or
    (Command='Cpageref') or FCleverCapitalise;
  Range:=(Command='crefrange') or (Command='Crefrange');
  NameOnly:=(Command='namecref') or (Command='nameCref') or (Command='lcnamecref');
  Parts:=TStringList.Create; Types:=TStringList.Create; Numbers:=TStringList.Create;
  try
    Parts.Delimiter:=','; Parts.StrictDelimiter:=True; Parts.DelimitedText:=Keys;
    for I:=0 to Parts.Count-1 do begin
      Item:=FindLabel(Trim(Parts[I])); Parts.Objects[I]:=Item;
      Kind:=''; if Item<>nil then Kind:=Item.Kind;
      if PageRefs then Kind:='page';
      if Types.IndexOf(Kind)<0 then Types.Add(Kind);
    end;
    Result:='';
    for I:=0 to Types.Count-1 do begin
      Kind:=Types[I]; Numbers.Clear; Caption:='';
      for J:=0 to Parts.Count-1 do begin
        Item:=TContextLabel(Parts.Objects[J]);
        if not PageRefs and (((Item=nil) and (Kind<>'')) or ((Item<>nil) and (Item.Kind<>Kind))) then Continue;
        Value:='??';
        if PageRefs then begin
          Value:=PageNumber(Item,Trim(Parts[J]));
          if Numbers.IndexOf(Value)<0 then Numbers.Add(Value); Caption:='page';
        end else begin
          if Item<>nil then begin if Item.Number<>'' then Value:=Item.Number; Caption:=LowerCase(Item.Title); end;
          Numbers.Add(Value);
        end;
      end;
      if (Kind='equation') and not FCleverNoAbbrev then begin Caption:='eq.'; Plural:='eqs.'; end
      else begin if Caption='' then Caption:=Kind; Plural:=Caption+'s'; end;
      if FReferenceNames.Values[Kind+':one']<>'' then Caption:=FReferenceNames.Values[Kind+':one'];
      if Numbers.Count>1 then begin
        Caption:=Plural;
        if FReferenceNames.Values[Kind+':many']<>'' then Caption:=FReferenceNames.Values[Kind+':many'];
      end;
      if Capital then begin
        if FReferenceNames.Values[Kind+':capital-one']<>'' then begin
          if Numbers.Count>1 then Caption:=FReferenceNames.Values[Kind+':capital-many']
          else Caption:=FReferenceNames.Values[Kind+':capital-one'];
        end else if Caption<>'' then Caption[1]:=UpCase(Caption[1]);
      end;
      Group:=''; J:=0;
      while J<Numbers.Count do begin
        Finish:=J;
        while (Finish+1<Numbers.Count) and Consecutive(Numbers[Finish],Numbers[Finish+1]) do Inc(Finish);
        if Range or (Finish-J>=2) then begin
          if Range then Finish:=Numbers.Count-1;
          Value:=Number(J)+ReferenceDash+Number(Finish);
        end else begin Finish:=J; Value:=Number(J); end;
        if Group<>'' then begin if Finish=Numbers.Count-1 then Group:=Group+' and ' else Group:=Group+', '; end;
        Group:=Group+Value; J:=Finish+1;
      end;
      Prefix:=Caption;
      if not NameOnly then begin
        if Command='labelcref' then Prefix:='';
        if Prefix<>'' then Prefix:=Prefix+' '; Prefix:=Prefix+Group;
      end;
      if Result<>'' then Result:=Result+' and '; Result:=Result+Prefix;
    end;
    if Result='' then Result:='??';
  finally Numbers.Free; Types.Free; Parts.Free; end;
end;
procedure TTeXContext.LabelNames(Dest:TStrings);
var I:Integer;
begin Dest.Clear; for I:=0 to FLabels.Count-1 do Dest.Add(FLabels[I]); end;
procedure TTeXContext.TheoremNames(Dest:TStrings);
var I:Integer;
begin Dest.Clear; for I:=0 to FTheorems.Count-1 do Dest.Add(FTheorems[I]); end;
procedure TTeXContext.UpdateCounter(const Name:string; Operation:TTeXIntegerOperation; const Operand:string);
var Assignment:TTeXRegisterAssignment;
begin
  Assignment:=Default(TTeXRegisterAssignment); Assignment.Name:='c@'+Name;
  Assignment.Operation:=Operation; Assignment.Operand:=Operand; FCounterRegistry.ApplyRegister(Assignment);
end;
function TTeXContext.CounterNumber(const Name,Within:string; DefaultChapter:Boolean; Depth:Integer):string;
var Prefix:string; Info:TTheoremInfo;
begin
  if SectionIndex(Name)>=0 then Exit(FStyles.HeadingNumber(FSections,Name));
  Result:=IntToStr(FCounterRegistry.CounterValue(Name));
  if (Within<>'') and (Depth<16) and not (DefaultChapter and (FSections.Values[1]<=0)) then begin
    Info:=Theorem(Within);
    if (Info<>nil) and (Info.Counter=Within) then Prefix:=CounterNumber(Within,Info.Within,False,Depth+1)
    else Prefix:=CounterNumber(Within,'',False,Depth+1);
    Result:=Prefix+'.'+Result;
  end;
  Result:=FCounterRegistry.CounterRepresentation(Name,Result);
end;
function TTeXContext.Advance(const Name,Within:string; DefaultChapter:Boolean):string;
begin
  if not FCounterRegistry.IsDefined('c@'+Name) then UpdateCounter(Name,ioDeclare);
  UpdateCounter(Name,ioStep);
  Result:=CounterNumber(Name,Within,DefaultChapter);
end;
procedure TTeXContext.InitializeScriptSpace(const Text:string; HeaderLength:Integer);
var First:TMathSpans; Scope:TMacroRegistry; Prefix:string;
begin
  { LuaTeX initializes space_after_script for all styles on the first
    math conversion. Later changes to the legacy register leave it intact. }
  FLuaScriptSpace:=FBaseRegistry.Lengths.Values[lmScriptSpace];
  if (FStyleEngine<>'lualatex') or (Pos('\scriptspace',Text,HeaderLength+1)=0) then Exit;
  First:=FindMath(Text,HeaderLength+1,True); if Length(First)=0 then Exit;
  Prefix:=Copy(Text,HeaderLength+1,First[0].First-HeaderLength-1);
  if Pos('\scriptspace',Prefix)=0 then Exit;
  Scope:=FBaseRegistry.Clone;
  try
    Scope.ApplyBody(TeXContextDeclarations(Prefix,True,True),FStyleDirectory,0);
    FLuaScriptSpace:=Scope.Lengths.Values[lmScriptSpace];
  finally Scope.Free; end;
end;

procedure TTeXContext.Load(const Source:string; const Directory,Engine:string);
begin LoadContext(Source,Directory,Engine,nil); end;
procedure TTeXContext.Load(Document:TTeXDocument; const Directory,Engine:string);
begin LoadContext(Document.Source,Directory,Engine,Document); end;
procedure TTeXContext.LoadContext(Source:string; const Directory,Engine:string; Document:TTeXDocument);
type TFrame=record Env,Tag,Keys:string; Start,Row:Integer; Equation,Numbered,Suppressed,HasTag,BareTag:Boolean; end;
     TCurrentReference=record Number,Title,Kind,Caption:string; end;
     TAlignmentScope=record
       Closing,Environment:string;
       Alignment:TParagraphAlignmentState; TextStyle:TTeXTextStyle; TopSkip:Double;
       Reference:TCurrentReference; RestoreReference:Boolean;
     end;
var Header:TTeXHeader; TheoremArgs:TTeXTheoremArguments; P,A,Q,I,J,N,Level,HeaderLength,FrameAfter:Integer; Cmd,Name,Title,Style,Shared,Within,Value,LastNumber,LastTitle,LastType,LastCaption,EquationWithin,Preamble,NewKey:string;
    T:TTheoremInfo; M:TContextMark; LabelInfo:TContextLabel; Frames:array of TFrame; F:TFrame; Star,DefaultEquationChapter,DefaultChapter:Boolean;
    Presentation:Boolean; SlideFrame:TBeamerFrame;
    TrackAlignment,TrackSkips,TrackPenalties,TrackTopSkip,TrackLengths,TrackSkipStyle:Boolean;
    TrackParskip,ParskipLoaded,TrackCTeX,CTeXLoaded:Boolean;
    ClassPackageOptions,PassedParskipOptions,PassedCTeXOptions,CTeXIndent:string;
    AlignmentDepth:Integer; Alignment,NextAlignment:TParagraphAlignmentState; Mode:TParagraphAlignment;
    AlignmentScopes:array of TAlignmentScope;
    SkipAssignment:TParagraphSkipAssignment; SkipStyle:TTeXTextStyle;
    PenaltyKind:TTeXPenaltyKind; PagePenalty:Integer;
    CounterAssignment:TTeXRegisterAssignment;
    TrackReferenceScopes:Boolean;
    TopSkip,NextTopSkip:Double; LengthAssignment:TLayoutLengthAssignment; TopSkipGlue:TTeXGlue;
    LayoutLengths:TLengthContext;
  procedure ChangeAlignment(const Next:TParagraphAlignmentState);
  var Index:Integer;
  begin
    if (Next.Mode=Alignment.Mode) and CompareMem(@Next.Skips,@Alignment.Skips,SizeOf(Next.Skips)) and
      CompareMem(@Next.Penalties,@Alignment.Penalties,SizeOf(Next.Penalties)) and
      CompareMem(@Next.Lengths,@Alignment.Lengths,SizeOf(Next.Lengths)) then Exit;
    Alignment:=Next; Index:=FAlignmentEventCount;
    if Index=Length(FAlignmentEvents) then SetLength(FAlignmentEvents,Max(16,Index*2));
    FAlignmentEvents[Index].Offset:=P-1;
    FAlignmentEvents[Index].Alignment:=Alignment;
    FAlignmentEvents[Index].Key:=ParagraphAlignmentKey(Alignment); Inc(FAlignmentEventCount);
  end;
  procedure RecordParagraphLengths;
  begin
    NextAlignment:=Alignment; NextAlignment.Lengths:=SkipStyle.Lengths;
    ChangeAlignment(NextAlignment);
  end;
  procedure RecordHeadingBody(const Command:string; Starred:Boolean);
  var Heading:THeadingFormat; After:Integer;
  begin
    Heading:=FStyles.Heading(Command,Starred);
    if Heading.IndentAfter or (Heading.Shape='runin') or (Copy(Source,P-1,1)<>'}') then Exit;
    if FHeadingBodyCount=Length(FHeadingBodies) then SetLength(FHeadingBodies,Max(16,FHeadingBodyCount*2));
    After:=P; SkipTeXSpace(Source,After);
    FHeadingBodies[FHeadingBodyCount].First:=P-1;
    FHeadingBodies[FHeadingBodyCount].Last:=After-1; Inc(FHeadingBodyCount);
  end;
  procedure ChangeTopSkip(Points:Double);
  var Index:Integer;
  begin
    if TopSkip=Points then Exit;
    TopSkip:=Points; Index:=FTopSkipEventCount;
    if Index=Length(FTopSkipEvents) then SetLength(FTopSkipEvents,Max(8,Index*2));
    FTopSkipEvents[Index].Offset:=P-1; FTopSkipEvents[Index].Points:=Points;
    Inc(FTopSkipEventCount);
  end;
  procedure OpenAlignmentScope(const Closing:string; const Environment:string='');
  begin
    if AlignmentDepth=Length(AlignmentScopes) then SetLength(AlignmentScopes,Max(16,AlignmentDepth*2));
    AlignmentScopes[AlignmentDepth].Closing:=Closing;
    AlignmentScopes[AlignmentDepth].Environment:=Environment;
    AlignmentScopes[AlignmentDepth].Alignment:=Alignment;
    if TrackSkipStyle then AlignmentScopes[AlignmentDepth].TextStyle:=SkipStyle;
    if TrackTopSkip then AlignmentScopes[AlignmentDepth].TopSkip:=TopSkip;
    if TrackReferenceScopes then with AlignmentScopes[AlignmentDepth] do begin
      Reference.Number:=LastNumber; Reference.Title:=LastTitle;
      Reference.Kind:=LastType; Reference.Caption:=LastCaption; RestoreReference:=False;
    end;
    Inc(AlignmentDepth);
  end;
  procedure CloseAlignmentScope(const Closing:string; const Environment:string='');
  begin
    if (AlignmentDepth=0) or (AlignmentScopes[AlignmentDepth-1].Closing<>Closing) or
       (AlignmentScopes[AlignmentDepth-1].Environment<>Environment) then Exit;
    Dec(AlignmentDepth);
    ChangeAlignment(AlignmentScopes[AlignmentDepth].Alignment);
    if TrackSkipStyle then SkipStyle:=AlignmentScopes[AlignmentDepth].TextStyle;
    if TrackTopSkip then ChangeTopSkip(AlignmentScopes[AlignmentDepth].TopSkip);
    if TrackReferenceScopes then with AlignmentScopes[AlignmentDepth] do begin
      if RestoreReference then begin
        LastNumber:=Reference.Number; LastTitle:=Reference.Title;
        LastType:=Reference.Kind; LastCaption:=Reference.Caption;
      end;
      Reference:=Default(TCurrentReference);
    end;
    AlignmentScopes[AlignmentDepth].Environment:='';
  end;
  procedure DollarScope;
  var Delimiter:string; After:Integer;
  begin
    After:=P+1;
    if Copy(Source,After,1)='$' then Inc(After);
    Delimiter:=Copy(Source,P,After-P);
    if (AlignmentDepth>0) and (AlignmentScopes[AlignmentDepth-1].Closing=Delimiter) then begin
      P:=After; CloseAlignmentScope(Delimiter); Dec(P,Length(Delimiter));
    end else OpenAlignmentScope(Delimiter);
  end;
  procedure SkipArguments;
  begin
    if Copy(Source,P,1)='*' then Inc(P);
    repeat
      Q:=P; SkipTeXSpace(Source,Q);
      if Copy(Source,Q,1)='{' then begin P:=Q; ReadTeXGroup(Source,P,'{','}'); end
      else if Copy(Source,Q,1)='[' then begin P:=Q; ReadTeXGroup(Source,P,'[',']'); end
      else Break;
    until P>Length(Source);
  end;
  function EquationFrame:Integer;
  begin
    Result:=High(Frames);
    while (Result>=0) and not Frames[Result].Equation do Dec(Result);
  end;
  procedure LoadParskip(const Options:string);
  var Config:TParskipOptions; Glue:TTeXGlue; Assignment:TParagraphSkipAssignment;
      Indent:TLayoutLengthAssignment;
    function ReadGlue(const Text:string; out Glue:TTeXGlue):Boolean;
    var At:Integer; Space:THorizontalSpace;
    begin
      At:=1;
      if not ReadVerticalSkip(Text,'vskip',At,Space,Engine,RegistryLengths(FCounterRegistry)) then Exit(False);
      SkipTeXSpace(Text,At); if At<=Length(Text) then Exit(False);
      Glue:=ParagraphGlue(Space,SkipStyle,Directory); Result:=True;
    end;
  begin
    if ParskipLoaded then Exit;
    ParskipLoaded:=True; Config:=Default(TParskipOptions);
    ReadParskipOptions(ClassPackageOptions,Config); ReadParskipOptions(PassedParskipOptions,Config);
    ReadParskipOptions(Options,Config);
    { parskip.sty sets natural parskip to half the current baseline skip
      by default and adds one fil to its configured parfillskip. }
    SkipStyle.Lengths.Width[llParSkip]:=TextBaselineSkip(SkipStyle)/2;
    if ReadGlue(Config.Skip,Glue) then SkipStyle.Lengths.Width[llParSkip]:=Glue.Width;
    if Config.Indent<>'\parindent' then begin
      Indent:=Default(TLayoutLengthAssignment); Indent.Target:=llParIndent;
      if not ReadLiteralDimension(Config.Indent,Indent.Space.Width) then Indent.Space.Width:=Default(TSpaceDimension);
      ApplyParagraphLength(SkipStyle,Indent,Directory);
    end else SkipStyle.Lengths.IndentAssigned:=True;
    NextAlignment:=Alignment; NextAlignment.Lengths:=SkipStyle.Lengths;
    NextAlignment.Skips[psFinal]:=JustifiedParagraphSkips[psFinal];
    if ReadGlue(Config.Fill,Glue) then begin
      Assignment:=Default(TParagraphSkipAssignment); Assignment.Target:=psFinal; Assignment.Add:=True;
      ApplyParagraphSkip(NextAlignment,Assignment,Glue);
    end;
    ChangeAlignment(NextAlignment);
  end;
  procedure ResetCTeXIndent;
  var Indent:TLayoutLengthAssignment;
  begin
    { CTeX updates automatic indentation during font selection and preserves zero. }
    if (CTeXIndent='') or (SkipStyle.Lengths.Width[llParIndent]=0) then Exit;
    Indent:=Default(TLayoutLengthAssignment); Indent.Target:=llParIndent;
    if not ReadLiteralDimension(CTeXIndent,Indent.Space.Width) and
       not ReadLiteralDimension(CTeXIndent+'\ccwd',Indent.Space.Width) then Exit;
    ApplyParagraphLength(SkipStyle,Indent,Directory);
  end;
  procedure LoadCTeXIndent(const Options:string);
  var P:Integer; Key,Value:string;
  begin
    if CTeXLoaded then Exit;
    CTeXLoaded:=True;
    if CTeXChineseScheme(Options) then CTeXIndent:='2\ccwd';
    P:=1;
    while P<=Length(Options) do begin
      SplitTeXOption(NextTeXListItem(Options,P),Key,Value);
      if Key<>'autoindent' then Continue;
      case Value of
        '', 'true':CTeXIndent:='2\ccwd';
        'false':CTeXIndent:='';
        else CTeXIndent:=Value;
      end;
    end;
    ResetCTeXIndent; RecordParagraphLengths;
  end;
  procedure ReferenceOptions(const Value,Packages:string);
  var First:Integer;
  begin
    if (Packages<>'') and not TeXListContains(Packages,'cleveref') then Exit;
    First:=1;
    while First<=Length(Value) do case NextTeXListItem(Value,First) of
      'capitalise','capitalize':FCleverCapitalise:=True;
      'noabbrev':FCleverNoAbbrev:=True;
    end;
  end;
  procedure HeadingLabels(const Caption:string; Offset:Integer);
  var K,A:Integer; Key,Cmd:string;
  begin
    K:=1;
    while NextTeXCommand(Caption,K,Cmd,@A) do begin
      if Cmd<>'label' then Continue;
      Key:=ReadTeXGroup(Caption,K,'{','}');
      DefineLabel(Key,LastNumber,LastTitle,LastType,LastCaption,Offset+A-1);
    end;
  end;
  procedure FinishEquation;
  var Keys:TStringList; K:Integer;
  begin
    if Length(Frames)=0 then Exit;
    F:=Frames[High(Frames)]; if not F.Equation then Exit;
    M:=TContextMark.Create; M.Offset:=F.Start; M.Row:=F.Row; M.Title:=FStyles.Name('equationautorefname','Equation'); M.Labels:=F.Keys; M.BareTag:=F.BareTag;
    if F.HasTag then M.Number:=F.Tag
    else if F.Numbered and not F.Suppressed then M.Number:=Advance('equation',EquationWithin,DefaultEquationChapter);
    RecordCounters;
    FMarks.Add(M); LastNumber:=M.Number; LastTitle:=M.Title;
    if F.Keys<>'' then begin
      Keys:=TStringList.Create;
      try
        Keys.Delimiter:=','; Keys.StrictDelimiter:=True; Keys.DelimitedText:=F.Keys;
        for K:=0 to Keys.Count-1 do begin
          LabelInfo:=FindLabel(Keys[K]);
          if LabelInfo<>nil then DefineLabel(Keys[K],M.Number,M.Title,'equation','',LabelInfo.Offset);
        end;
      finally Keys.Free; end;
    end;
    Inc(Frames[High(Frames)].Row); Frames[High(Frames)].Tag:=''; Frames[High(Frames)].Keys:='';
    Frames[High(Frames)].Suppressed:=False; Frames[High(Frames)].HasTag:=False; Frames[High(Frames)].BareTag:=False;
  end;
  procedure ResetDependents(const Counter:string; Depth:Integer=0);
  var I:Integer; Info:TTheoremInfo;
    procedure Reset(const Name:string);
    begin UpdateCounter(Name,ioSet,'0'); ResetDependents(Name,Depth+1); end;
  begin
    if Depth>16 then Exit;
    for I:=0 to FTheorems.Count-1 do begin
      Info:=TTheoremInfo(FTheorems.Objects[I]);
      if (Info.Within=Counter) and (Info.Counter<>Counter) then Reset(Info.Counter);
    end;
    if (EquationWithin=Counter) and (Counter<>'equation') then Reset('equation');
    if Counter='chapter' then begin Reset('footnote'); Reset('figure'); Reset('table'); end;
  end;
  procedure PageNumbering(const Style:string; Value:Integer; Relative:Boolean=False);
  var N:Integer;
  begin
    N:=Length(FPageNumbers); SetLength(FPageNumbers,N+1); FPageNumbers[N].Offset:=FScanOffset;
    FPageNumbers[N].Value:=Value; FPageNumbers[N].Style:=Style; FPageNumbers[N].Relative:=Relative;
  end;
begin
  if (Source=FLoadedSource) and (Directory=FLoadedDirectory) and (Engine=FLoadedEngine) and (FLoadedSource<>'') then Exit;
  FPreviewPrefix:='';
  FreeAndNil(NativePageJob);
  FLoadedSource:=Source; FLoadedDirectory:=Directory; FLoadedEngine:=Engine; FCounterEventCount:=0;
  FAlignmentEventCount:=0; FTopSkipEventCount:=0; FHeadingBodyCount:=0;
  Source:=ActiveTeXSource(Source,Engine);
  FSourcePages:=nil; FPageNumbers:=nil; FPageCount:=0; NativePageWidth:=0; Inc(FPageRevision);
  if Source='' then FreeAndNil(NativePageMeasurements);
  for I:=0 to FTheorems.Count-1 do FTheorems.Objects[I].Free;
  FAliases.Clear; FTheorems.Clear; FLabels.Clear; FMarks.Clear;
  FReferenceNames.Clear;
  FCleverCapitalise:=False; FCleverNoAbbrev:=False;
  Header:=TeXHeader(Source); HeaderLength:=Header.Size;
  { Standalone layout also receives a bare preamble from the document editor. }
  if (HeaderLength=0) and (Header.ClassAt>0) then HeaderLength:=Length(Source);
  Preamble:=Copy(Source,1,HeaderLength);
  Presentation:=BeamerSettings(Preamble).Enabled; FrameAfter:=0;
  FInitialAlignment:=DefaultParagraphAlignment(Presentation); AlignmentDepth:=0;
  TrackSkips:=HasParagraphSkips(Source);
  TrackTopSkip:=Pos('\topskip',Source)>0;
  TrackParskip:=Pos('parskip',Preamble)>0; ParskipLoaded:=False;
  TrackCTeX:=Pos('ctex',Preamble)>0; CTeXLoaded:=False;
  PassedParskipOptions:=''; PassedCTeXOptions:=''; CTeXIndent:='';
  TrackLengths:=HasParagraphLengths(Source) or TrackParskip or TrackCTeX;
  TrackSkipStyle:=TrackSkips or TrackTopSkip or TrackLengths;
  FInitialTopSkip:=DocumentFontPoints(Preamble); TopSkip:=FInitialTopSkip;
  TrackPenalties:=(Pos('penalty',Source)>0) or (Pos('\samepage',Source)>0) or
    (Pos('tolerance',Source)>0) or (Pos('demerits',Source)>0) or (Pos('hyphenmin',Source)>0) or
    (Pos('\uchyph',Source)>0) or (Pos('\sloppy',Source)>0) or (Pos('\fussy',Source)>0);
  TrackReferenceScopes:=Pos('\refstepcounter',Source)>0;
  TrackAlignment:=TrackSkipStyle or TrackPenalties or TrackReferenceScopes or (Pos('\centering',Source)>0) or
    (Pos('\raggedleft',Source)>0) or (Pos('\raggedright',Source)>0);
  SkipStyle.Points:=FInitialTopSkip;
  if TrackSkipStyle then begin
    SkipStyle:=InitialTextStyle(Preamble,Directory,Engine,nil,False);
    SkipStyle.Lengths.Width[llParIndent]:=DocumentClassParagraphIndent(Preamble,SkipStyle.Points,Engine);
    FInitialAlignment.Lengths:=SkipStyle.Lengths;
  end else FInitialAlignment.Lengths.Width[llParIndent]:=DocumentClassParagraphIndent(Preamble,0,Engine);
  Alignment:=FInitialAlignment; FInitialAlignmentKey:=ParagraphAlignmentKey(FInitialAlignment);
  if (Preamble<>FStyleSource) or (Directory<>FStyleDirectory) or (Engine<>FStyleEngine) or (FStyleSource='') then begin
    FStyleDeclarations:=''; FreeAndNil(FParagraphStyles);
    if FBaseRegistry=nil then FBaseRegistry:=TMacroRegistry.Create;
    FBaseRegistry.Load(Preamble,Directory,Engine);
    FBaseStyles.Load(Preamble,Directory,FBaseRegistry);
    FStyleSource:=Preamble; FStyleDirectory:=Directory; FStyleEngine:=Engine;
  end;
  FStyles.Assign(FBaseStyles); FCounterRegistry:=FStyles.CounterRegistry;
  if Presentation then for Name in TStringArray.Create('theorem','corollary','fact','lemma','problem','solution',
    'definition','definitions','example','examples') do begin
    T:=TTheoremInfo.Create; T.Name:=Name; T.Title:=UpCase(Name[1])+Copy(Name,2,MaxInt);
    T.Style:=BeamerTheoremStyle(Name); T.Counter:='theorem';
    if Pos('envcountsect',Preamble)>0 then T.Within:='section';
    FTheorems.AddObject(Name,T);
  end;
  FInitialSections:=FCounterRegistry.Sections;
  if not FInitialSections.Enabled then FInitialSections:=InitialSectionState(FStyles.HasChapters,FStyles.NumberDepth);
  FSections:=FInitialSections; FCounterRegistry.Sections:=FSections;
  FInitialCounters:=FCounterRegistry.DocumentCounterValues;
  P:=1; Style:='plain'; LastNumber:=''; LastTitle:=''; LastType:=''; LastCaption:=''; Frames:=nil; EquationWithin:='';
  DefaultEquationChapter:=FStyles.HasChapters;
  if DefaultEquationChapter then EquationWithin:='chapter';
  while P<=Length(Source) do
  begin
    FScanOffset:=P-1;
    if Source[P]='%' then begin while (P<=Length(Source)) and (Source[P]<>#10) do Inc(P); Continue; end;
    if TrackAlignment then case Source[P] of
      '{':OpenAlignmentScope('}');
      '}':begin Inc(P); CloseAlignmentScope('}'); Continue; end;
      '$':DollarScope;
    end;
    if (Source[P]='$') and (P<Length(Source)) and (Source[P+1]='$') then begin
      A:=P-1; Inc(P,2);
      if (Length(Frames)>0) and (Frames[High(Frames)].Env='$$') then begin FinishEquation; SetLength(Frames,Length(Frames)-1); end
      else begin
        F.Env:='$$'; F.Start:=A; F.Row:=0; F.Equation:=True; F.Numbered:=False; F.Suppressed:=False; F.HasTag:=False; F.BareTag:=False; F.Tag:=''; F.Keys:='';
        SetLength(Frames,Length(Frames)+1); Frames[High(Frames)]:=F;
      end; Continue;
    end;
    if Source[P]<>'\' then begin Inc(P); Continue; end;
    if (P>HeaderLength) and SelectTeXBranch(Source,P,FCounterRegistry) then Continue;
    Q:=P; if ReadTeXDefinition(Source,Q) or ReadTeXSwitch(Source,Q,FCounterRegistry) then begin
      if P>Length(Preamble) then FStyles.Apply(Copy(Source,P,Q-P),False,@FSections); P:=Q; Continue;
    end;
    if SkipTeXLiteral(Source,Q) then begin P:=Q; Continue; end;
    A:=P-1; Cmd:=ReadTeXCommand(Source,P);
    if TrackAlignment then begin
      if ReadParagraphAlignment(Cmd,Mode) and FStyles.StandardDefinition(Cmd) then begin
        NextAlignment:=Alignment;
        SetParagraphAlignment(NextAlignment,Mode); ChangeAlignment(NextAlignment); Continue;
      end;
      Q:=P;
      if TrackPenalties and ReadPenaltySetting(Source,Cmd,Q,PenaltyKind,PagePenalty) and
         FStyles.StandardDefinition(Cmd) then begin
        P:=Q; NextAlignment:=Alignment;
        SetParagraphPenalty(NextAlignment,PenaltyKind,PagePenalty,Cmd,SkipStyle.Points);
        SkipStyle.Lengths:=NextAlignment.Lengths;
        ChangeAlignment(NextAlignment); Continue;
      end;
      if TrackSkipStyle and SpacingAssignment(Cmd) and FStyles.StandardDefinition(Cmd) then begin
        LayoutLengths:=FCounterRegistry.Lengths; SetTextLengths(LayoutLengths,SkipStyle);
        LayoutLengths.Put(lmTopSkip,TopSkip);
        Q:=P;
        if (TrackTopSkip or TrackLengths) and
          ReadLayoutLengthAssignment(Source,Cmd,Q,LengthAssignment,[llTopSkip]+ParagraphLengthRegisters,Engine,@LayoutLengths) then begin
          P:=Q;
          if LengthAssignment.Target=llTopSkip then begin
            TopSkipGlue:=ParagraphGlue(LengthAssignment.Space,SkipStyle,Directory); NextTopSkip:=TopSkipGlue.Width;
            if LengthAssignment.Add then NextTopSkip:=NextTopSkip+TopSkip;
            NextTopSkip:=EnsureRange(NextTopSkip,-16384,16384);
            if LengthAssignment.Global then for I:=0 to AlignmentDepth-1 do AlignmentScopes[I].TopSkip:=NextTopSkip;
            ChangeTopSkip(NextTopSkip);
          end else begin
            ApplyParagraphLength(SkipStyle,LengthAssignment,Directory);
            if LengthAssignment.Global then for I:=0 to AlignmentDepth-1 do with AlignmentScopes[I] do begin
              CopyParagraphLength(TextStyle.Lengths,SkipStyle.Lengths,LengthAssignment.Target);
              Alignment.Lengths:=TextStyle.Lengths;
            end;
            RecordParagraphLengths;
          end;
          Continue;
        end;
        if TrackSkips then begin
          Q:=P;
          if ReadParagraphSkipAssignment(Source,Cmd,Q,SkipAssignment,Engine,@LayoutLengths) then begin
            P:=Q; NextAlignment:=Alignment;
            ApplyParagraphSkip(NextAlignment,SkipAssignment,ParagraphGlue(SkipAssignment.Space,SkipStyle,Directory));
            ChangeAlignment(NextAlignment); Continue;
          end;
        end;
      end;
      if TrackSkipStyle and IsTextStyleSwitch(Cmd) and
        FStyles.StandardDefinition(Cmd) then begin
        ReadTextStyleArguments(Source,Cmd,P); ApplyTextStyle(SkipStyle,Copy(Source,A+1,P-A-1),Directory);
        if TrackLengths then RecordParagraphLengths;
        Continue;
      end;
      if TrackLengths and (Cmd='begin') then begin
        Q:=P;
        if ReadTeXGroup(Source,Q,'{','}')='document' then begin
          P:=Q; ApplyTextStyle(SkipStyle,'\normalsize',Directory);
          ResetCTeXIndent; RecordParagraphLengths; Continue;
        end;
      end;
      case Cmd of
        'begingroup':OpenAlignmentScope('endgroup');
        'bgroup':OpenAlignmentScope('}');
        'endgroup':CloseAlignmentScope('endgroup');
        'egroup':CloseAlignmentScope('}');
        '(':OpenAlignmentScope(')');
        '[':OpenAlignmentScope(']');
        ')',']':CloseAlignmentScope(Cmd);
      end;
    end;
    if Presentation and (A>=HeaderLength) then begin
      if ((Cmd='begin') or (Cmd='frame')) and ReadBeamerFrame(Source,A+1,SlideFrame) then begin
        FrameAfter:=SlideFrame.After;
        if (SlideFrame.Selection<>'0') and (Pos('noframenumbering',SlideFrame.Options)=0) then Advance('framenumber','');
        RecordCounters;
      end else if (Cmd='maketitle') and (P>=FrameAfter) then begin Advance('framenumber',''); RecordCounters; end;
    end;
    if (Cmd='crefname') or (Cmd='Crefname') then begin
      Name:=ReadTeXGroup(Source,P,'{','}'); Value:=ReadTeXGroup(Source,P,'{','}'); Title:=ReadTeXGroup(Source,P,'{','}');
      Within:=''; if Cmd='Crefname' then Within:='capital-';
      FReferenceNames.Values[Name+':'+Within+'one']:=Value; FReferenceNames.Values[Name+':'+Within+'many']:=Title; Continue;
    end;
    if (Cmd='titleformat') or (Cmd='titlespacing') or (Cmd='ctexset') then begin
      SkipArguments;
      if A>=HeaderLength then FStyles.Apply(Copy(Source,A+1,P-A-1));
      Continue;
    end;
    if Cmd='pagenumbering' then begin PageNumbering(ReadTeXGroup(Source,P,'{','}'),1); Continue; end;
    if (HeaderLength=0) or (A<HeaderLength) then begin
      if (Cmd='documentclass') or IsPackageCommand(Cmd) then begin
        ReadPackageDeclaration(Source,P,Value,Name);
        if Cmd='documentclass' then begin
          if (Name='ctexart') or (Name='ctexbook') or (Name='ctexrep') or (Name='ctexbeamer') then
            LoadCTeXIndent(PassedCTeXOptions+','+Value);
          ClassPackageOptions:=Value; Name:='';
        end else if TrackParskip or TrackCTeX then begin
          I:=1;
          while I<=Length(Name) do case NextTeXListItem(Name,I) of
            'ctex':LoadCTeXIndent(ClassPackageOptions+','+PassedCTeXOptions+','+Value);
            'parskip':LoadParskip(Value);
          end;
        end;
        ReferenceOptions(Value,Name); Continue;
      end;
      if Cmd='PassOptionsToPackage' then begin
        Value:=ReadTeXGroup(Source,P,'{','}'); Name:=ReadTeXGroup(Source,P,'{','}');
        if TrackParskip and not ParskipLoaded and TeXListContains(Name,'parskip') then
          PassedParskipOptions:=PassedParskipOptions+','+Value;
        if TrackCTeX and not CTeXLoaded and TeXListContains(Name,'ctex') then
          PassedCTeXOptions:=PassedCTeXOptions+','+Value;
        ReferenceOptions(Value,Name); Continue;
      end;
    end;
    { Configuration arguments are data, not body headings or equations. }
    if (HeaderLength>0) and (A<HeaderLength) and
      not ((Cmd='theoremstyle') or (Cmd='newtheoremstyle') or (Cmd='newtheorem') or
        (Cmd='newaliascnt') or (Cmd='aliascntresetthe') or (Cmd='numberwithin') or
        (Cmd='counterwithin') or (Cmd='setcounter') or (Cmd='addtocounter') or
        (Cmd='stepcounter') or (Cmd='refstepcounter') or (Cmd='newcounter')) then begin
      SkipArguments; Continue;
    end;
    { Citation text comes from source bibitems, or the citation key. Do not
      import stale bibliography output into the independent editor layout. }
    if Cmd='bibliography' then begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='[' then begin
      F.Env:='display'; F.Start:=A; F.Row:=0; F.Equation:=True; F.Numbered:=False; F.Suppressed:=False; F.HasTag:=False; F.BareTag:=False; F.Tag:=''; F.Keys:='';
      SetLength(Frames,Length(Frames)+1); Frames[High(Frames)]:=F; Continue;
    end;
    if (Cmd=']') and (Length(Frames)>0) and (Frames[High(Frames)].Env='display') then begin FinishEquation; SetLength(Frames,Length(Frames)-1); Continue; end;
    if Cmd='theoremstyle' then begin Style:=ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='newtheoremstyle' then
    begin for I:=1 to 9 do ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='newaliascnt' then begin
      Name:=ReadTeXGroup(Source,P,'{','}'); Value:=ReadTeXGroup(Source,P,'{','}');
      for I:=0 to FAliases.Count do begin
        if FAliases.Values[Value]='' then Break; Value:=FAliases.Values[Value];
      end;
      if (Name<>'') and (Name<>Value) then FAliases.Values[Name]:=Value;
      Continue;
    end;
    if Cmd='aliascntresetthe' then begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='newtheorem' then begin
      if not ReadTheoremArguments(Source,P,TheoremArgs) then Continue;
      Name:=TheoremArgs.Name; Shared:=TheoremArgs.Shared;
      if FAliases.Values[Shared]<>'' then Shared:=FAliases.Values[Shared];
      T:=TTheoremInfo.Create; T.Name:=Name; T.Title:=TheoremArgs.Title; T.Style:=Style; T.Starred:=TheoremArgs.Starred; T.Within:=TheoremArgs.Within;
      if Shared='' then T.Counter:=Name else begin T.Counter:=Shared; if Theorem(Shared)<>nil then begin T.Within:=Theorem(Shared).Within; T.Counter:=Theorem(Shared).Counter; end; end;
      I:=FTheorems.IndexOf(Name); if I>=0 then begin FTheorems.Objects[I].Free; FTheorems.Objects[I]:=T; end else FTheorems.AddObject(Name,T);
      if not TheoremArgs.Starred and (Shared='') and not FCounterRegistry.IsDefined('c@'+Name) then UpdateCounter(Name,ioDeclare);
      Continue;
    end;
    if (Cmd='numberwithin') or (Cmd='counterwithin') then
    begin Name:=ReadTeXGroup(Source,P,'{','}'); Within:=ReadTeXGroup(Source,P,'{','}'); if Name='equation' then begin EquationWithin:=Within; DefaultEquationChapter:=False; end; Continue; end;
    if (Cmd='appendix') or (Cmd='frontmatter') or (Cmd='mainmatter') or (Cmd='backmatter') then begin
      ApplySectionCommand(FSections,'\'+Cmd); FStyles.Apply('\'+Cmd);
      FCounterRegistry.Sections:=FSections;
      if Cmd='frontmatter' then PageNumbering('roman',1)
      else if Cmd='mainmatter' then PageNumbering('arabic',1);
      RecordCounters; Continue;
    end;
    if (Cmd='newcounter') or (Cmd='setcounter') or (Cmd='addtocounter') or
       (Cmd='stepcounter') or (Cmd='refstepcounter') then
    begin
      Q:=A+1; if not ReadTeXRegisterAssignment(Source,Q,CounterAssignment,FCounterRegistry) then Continue;
      P:=Q; Name:=Copy(CounterAssignment.Name,3,MaxInt);
      if Name='page' then begin
        if CounterAssignment.Operation=ioStep then PageNumbering('',1,True)
        else if (CounterAssignment.Operation in [ioSet,ioAdd]) and
          ResolveIntegerOperand(CounterAssignment.Operand,FCounterRegistry,N) then
          PageNumbering('',N,CounterAssignment.Operation=ioAdd);
      end;
      if A<HeaderLength then Continue;
      FCounterRegistry.ApplyRegister(CounterAssignment); FSections:=FCounterRegistry.Sections;
      if (CounterAssignment.Operation=ioStep) and FCounterRegistry.IsDefined(CounterAssignment.Name) then begin
        ResetDependents(Name);
        Level:=SectionIndex(Name);
        if Level>0 then for I:=Level+1 to High(SectionNames) do ResetDependents(SectionNames[I]);
        if Cmd='refstepcounter' then begin
          if AlignmentDepth>0 then AlignmentScopes[AlignmentDepth-1].RestoreReference:=True;
          Within:=''; DefaultChapter:=False;
          T:=Theorem(Name); if T<>nil then Within:=T.Within
          else if Name='equation' then begin Within:=EquationWithin; DefaultChapter:=DefaultEquationChapter; end
          else if FStyles.HasChapters and ((Name='figure') or (Name='table')) then begin Within:='chapter'; DefaultChapter:=True; end;
          LastNumber:=CounterNumber(Name,Within,DefaultChapter);
          LastType:=Name; Title:=Name; if Title<>'' then Title[1]:=UpCase(Title[1]);
          LastTitle:=FStyles.Name(Name+'autorefname',Title); LastCaption:='';
        end;
      end;
      RecordCounters; Continue;
    end;
    if (Cmd='footnote') or (Cmd='footnotemark') or (Cmd='footnotetext') then begin
      if not FStyles.StandardDefinition(Cmd) then Continue;
      SkipTeXSpace(Source,P);
      if Copy(Source,P,1)='[' then begin
        Value:=ReadTeXGroup(Source,P,'[',']');
        if TryStrToInt(Trim(Value),N) then begin
          I:=FCounterRegistry.CounterValue('footnote');
          UpdateCounter('footnote',ioSet,Value); Value:=CounterNumber('footnote','',False);
          UpdateCounter('footnote',ioSet,IntToStr(I));
        end;
      end else if Cmd='footnotetext' then Value:=CounterNumber('footnote','',False)
      else begin Value:=Advance('footnote',''); RecordCounters; end;
      M:=TContextMark.Create; M.Offset:=A; M.Counter:='footnote'; M.Number:=Value; FMarks.Add(M);
      if Cmd<>'footnotemark' then ReadTeXGroup(Source,P,'{','}'); Continue;
    end;
    Level:=SectionIndex(Cmd);
    if (Level>=0) and ((Level<>1) or FSections.Chapters) and FStyles.StandardDefinition(Cmd) then
    begin
      Star:=(P<=Length(Source)) and (Source[P]='*'); if Star then Inc(P);
      SkipTeXSpace(Source,P); if (P<=Length(Source)) and (Source[P]='[') then ReadTeXGroup(Source,P,'[',']');
      Value:=ReadTeXGroup(Source,P,'{','}'); RecordHeadingBody(Cmd,Star);
      if Star then begin HeadingLabels(Value,P-Length(Value)-2); Continue; end;
      M:=TContextMark.Create; M.Offset:=A; M.Counter:=Cmd; FMarks.Add(M);
      if FCounterRegistry.AdvanceSection(Cmd,False,nil) then begin
        FSections:=FCounterRegistry.Sections;
        LastType:=Cmd; LastCaption:=Value; LastNumber:=FStyles.HeadingNumber(FSections,Cmd); LastTitle:=Cmd;
        M.Number:=LastNumber; if Cmd='part' then LastTitle:='Part';
        LastTitle:=FStyles.Name(Cmd+'autorefname',LastTitle);
        if FSections.Appendix and (Level=2-Ord(FStyles.HasChapters)) then LastTitle:=FStyles.Name('appendixautorefname','Appendix');
        ResetDependents(Cmd);
        if Level>0 then for I:=Level+1 to High(SectionNames) do ResetDependents(SectionNames[I]);
        RecordCounters;
      end;
      HeadingLabels(Value,P-Length(Value)-2); Continue;
    end;
    if Cmd='begin' then
    begin
      Name:=ReadTeXGroup(Source,P,'{','}');
      if TrackAlignment and (Name<>'document') then OpenAlignmentScope('end',Name);
      if Presentation then ReadBeamerOverlay(Source,P);
      if IsTeXVerbatimEnvironment(Name) then
      begin Value:='\end{'+Name+'}'; Q:=Pos(Value,Copy(Source,P,MaxInt)); if Q>0 then Inc(P,Q-1+Length(Value)) else P:=Length(Source)+1; Continue; end;
      T:=Theorem(Name);
      if (T<>nil) or (Name='proof') then
      begin
        M:=TContextMark.Create; M.Offset:=A;
        if T<>nil then begin M.Title:=T.Title; if not T.Starred then M.Number:=Advance(T.Counter,T.Within); end else M.Title:=FStyles.Name('proofname','Proof');
        SkipTeXSpace(Source,P); if (P<=Length(Source)) and (Source[P]='[') then begin Value:=ReadTeXGroup(Source,P,'[',']'); if Name='proof' then M.Title:=Value else M.Note:=Value; end;
        FMarks.Add(M); LastNumber:=M.Number; if T<>nil then LastTitle:=FStyles.Name(T.Name+'autorefname',T.Title) else LastTitle:=M.Title;
        LastType:=Name; LastCaption:=M.Note;
      end;
      F.Env:=Name; F.Tag:=''; F.Keys:=''; F.Start:=A; F.Row:=0; F.Suppressed:=False; F.HasTag:=False; F.BareTag:=False;
      Value:=StringReplace(Name,'*','',[]);
      F.Equation:=(Value='equation') or (Value='align') or (Value='alignat') or (Value='gather') or (Value='eqnarray'); F.Numbered:=Pos('*',Name)=0;
      SetLength(Frames,Length(Frames)+1); Frames[High(Frames)]:=F; Continue;
    end;
    if (Cmd='\') and (Length(Frames)>0) then
    begin if Frames[High(Frames)].Equation and (Pos('equation',Frames[High(Frames)].Env)<>1) then FinishEquation; Continue; end;
    if Cmd='end' then
    begin
      Name:=ReadTeXGroup(Source,P,'{','}');
      if TrackAlignment then CloseAlignmentScope('end',Name);
      if (Length(Frames)>0) and (Frames[High(Frames)].Env=Name) then begin FinishEquation; SetLength(Frames,Length(Frames)-1); end;
      Continue;
    end;
    if (Cmd='caption') and (Length(Frames)>0) then begin
      Star:=(P<=Length(Source)) and (Source[P]='*'); if Star then Inc(P);
      SkipTeXSpace(Source,P); if (P<=Length(Source)) and (Source[P]='[') then ReadTeXGroup(Source,P,'[',']');
      Value:=ReadTeXGroup(Source,P,'{','}'); Name:='';
      for J:=High(Frames) downto 0 do begin
        Name:=StringReplace(Frames[J].Env,'*','',[]);
        if Name='wrapfigure' then Name:='figure' else if (Name='wraptable') or (Name='longtable') then Name:='table';
        if (Name='table') or (Name='figure') then Break;
      end;
      if (Name='table') or (Name='figure') then begin
        M:=TContextMark.Create; M.Offset:=A; M.Counter:=Name;
        if Name='figure' then Title:='Figure' else Title:='Table'; M.Title:=FStyles.Name(Name+'name',Title);
        Within:=''; if FStyles.HasChapters then Within:='chapter';
        if not Star then M.Number:=Advance(Name,Within,FStyles.HasChapters); M.Note:=Value; FMarks.Add(M);
        LastNumber:=M.Number; LastTitle:=FStyles.Name(Name+'autorefname',M.Title);
        LastType:=Name; LastCaption:=Value; HeadingLabels(Value,P-Length(Value)-2);
      end;
      Continue;
    end;
    if Cmd='tag' then
    begin
      I:=EquationFrame; if I<0 then Continue;
      Frames[I].BareTag:=(P<=Length(Source)) and (Source[P]='*');
      if Frames[I].BareTag then Inc(P);
      Frames[I].Tag:=ReadTeXGroup(Source,P,'{','}'); Frames[I].HasTag:=True; Continue;
    end;
    if (Cmd='notag') or (Cmd='nonumber') then begin I:=EquationFrame; if I>=0 then Frames[I].Suppressed:=True; end;
    if Cmd='label' then
    begin
      Name:=ReadTeXGroup(Source,P,'{','}'); if Name='' then Continue;
      DefineLabel(Name,LastNumber,LastTitle,LastType,LastCaption,A);
      I:=EquationFrame;
      if I>=0 then begin if Frames[I].Keys<>'' then Frames[I].Keys:=Frames[I].Keys+','; Frames[I].Keys:=Frames[I].Keys+Name; end;
    end;
  end;
  FActiveSource:=Source; InitializeScriptSpace(Source,HeaderLength);
  FBibliographyData.Load(Source,Directory,FCitations);
  { Equation marks are completed at their closing delimiter, so nested
    environments can arrive out of order. Sort the owned list once rather
    than scanning it for every heading, equation row and contents entry. }
  FMarks.Sort(@CompareContextMarks);
  if Length(FAlignmentEvents)>Max(16,FAlignmentEventCount*4) then SetLength(FAlignmentEvents,FAlignmentEventCount);
  if Length(FHeadingBodies)>Max(16,FHeadingBodyCount*4) then SetLength(FHeadingBodies,FHeadingBodyCount);
  if Length(FCounterEvents)>Max(32,FCounterEventCount*4) then SetLength(FCounterEvents,Max(32,FCounterEventCount*2));
  { Reuse the edited paragraph index when it represents the same input.
    Conditional branches and assembled projects use their active source. }
  if (Document<>nil) and (FActiveSource=FLoadedSource) then
    NewKey:=LayoutKey(Document.DeclarationsBefore(Document.Blocks.Count))
  else NewKey:=LayoutKey(TeXContextDeclarations(FActiveSource,False,True));
  if NewKey<>FLayoutKey then begin FLayoutKey:=NewKey; Inc(FLayoutRevision); end;
end;

{ Stream visible metadata into a fixed-size cache key. Prose edits can move
  source offsets without changing the layout of other paragraphs. }
function TTeXContext.LayoutKey(const Declarations:string):string;
var Hash:TSHA1Context; Digest:TSHA1Digest; I:Integer;
    L:TContextLabel; T:TTheoremInfo; M:TContextMark;
  procedure Number(Value:Integer);
  begin SHA1Update(Hash,Value,SizeOf(Value)); end;
  procedure Fields(const Values:array of string);
  var S:string;
  begin
    for S in Values do begin
      Number(Length(S));
      if S<>'' then SHA1Update(Hash,S[1],Length(S));
    end;
  end;
begin
  SHA1Init(Hash);
  Fields([FStyleSource,FLoadedDirectory,FLoadedEngine,Declarations,
    FCitations.Text,FReferenceNames.Text,FBibliographyData.LayoutSignature]);
  Number(FLuaScriptSpace); Number(FLabels.Count);
  for I:=0 to FLabels.Count-1 do begin
    L:=TContextLabel(FLabels.Objects[I]);
    Fields([FLabels[I],L.Number,L.Title,L.Kind,L.Caption]);
  end;
  Number(Length(FPageNumbers));
  for I:=0 to High(FPageNumbers) do begin
    Fields([FPageNumbers[I].Style]); Number(FPageNumbers[I].Value); Number(Ord(FPageNumbers[I].Relative));
  end;
  Number(FTheorems.Count);
  for I:=0 to FTheorems.Count-1 do begin
    T:=TTheoremInfo(FTheorems.Objects[I]);
    Fields([T.Name,T.Title,T.Style,T.Counter,T.Within]); Number(Ord(T.Starred));
  end;
  Number(FMarks.Count);
  for I:=0 to FMarks.Count-1 do begin
    M:=TContextMark(FMarks[I]);
    Fields([M.Number,M.Title,M.Labels,M.Note,M.Counter]); Number(Ord(M.BareTag));
  end;
  Number(FCounterEventCount);
  for I:=0 to FCounterEventCount-1 do with FCounterEvents[I] do begin
    Number(Ord(Sections.Appendix)); Number(Ord(Sections.MainMatter)); Number(Sections.NumberDepth);
    SHA1Update(Hash,Sections.Values,SizeOf(Sections.Values));
    SHA1Update(Hash,Values,SizeOf(Values));
  end;
  SHA1Final(Hash,Digest); Result:=SHA1Print(Digest);
end;
end.
