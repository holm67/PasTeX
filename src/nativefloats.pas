unit NativeFloats;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses NativePagination, MathSpacing, TeXDocumentMetrics;
const
  { Measure at a fixed 192 dpi. Zoom affects the final coordinates only. }
  PageDesignScale=192/120;
  PagePixelsPerPoint=192/72.27;
type
  TPageKind=(pkBody,pkSheet,pkLandscape,pkColumn,pkWide);
  { A slot is a vertical run on a sheet. The second column restarts at the
    same top but keeps increasing line coordinates in the paragraph editor. }
  TPageSlot=record
    Sheet,Inset:Integer;
    TwoColumns,Right:Boolean;
  end;
  TPageSlots=array of TPageSlot;
  TPageTextEdges=record
    Spacing:TInterlineSpacing;
    BaselineRemainder:Single;
    EndDepth,EndOffset:Integer;
    StartSkip,EndSkip,StartShrink,EndShrink:Word;
    StartsText,EndsText,SuppressBefore,SuppressAfter:Boolean;
  end;
  { A multicols passage may start part way through the current page.
    Store the first row's extent in design pixels, independently of zoom. }
  TColumnMeasure=record
    Top,Extent,Minimum,Room,Target:Integer;
  end;
  TPageBlock=record
    Lines:TPageLines;
    Spaces:TPageLineSpaces;
    Contributions:TPageLineContributions;
    NativeHeight,Top,Height:Integer;
    TrailingSpace:TPageSpace;
    TextEdges:TPageTextEdges;
    Columns:TColumnMeasure;
    Kind:TPageKind;
    FloatKind,Placement:string;
    Shifts:TPageShifts;
  end;
  TPageBlocks=array of TPageBlock;
  TFloatPageSettings=record
    Body,LandscapeBody,Pitch,TopSkip,MaxDepth,InTextSep,TextFloatSep,FloatSep,FloatPageSep:Integer;
    TopNumber,BottomNumber,TotalNumber,WideNumber,WideTextSep,WideSep:Integer;
    WideFraction,WidePageFraction:Double;
    TopFraction,BottomFraction,TextFraction,FloatPageFraction:Double;
    PixelsPerPoint,TopSkipRemainder:Double;
  end;
  TPageDesign=record
    Paper:TDocumentMeasurements;
    Settings:TFloatPageSettings;
    Width:array[TPageKind] of Integer;
  end;
function NextColumnFit(const Blocks:TPageBlocks; Start:Integer=0):Integer;
function PageDesign(const Preamble,Engine:string):TPageDesign;
function PageKind(const Source:string; Slides:Boolean; var TwoColumns:Boolean):TPageKind;
function FloatPageSettings(const Preamble:string; Body,Pitch:Integer; PixelsPerPoint:Double):TFloatPageSettings;
procedure ReadPageFloat(const Source:string; out Kind,Placement:string);
function LayoutPageBlocks(var Blocks:TPageBlocks; const Defaults:TFloatPageSettings;
  const Sources:TSourcePages=nil; TopSkipAt:TPageTopSkipLookup=nil):Integer;
function LayoutDocumentPages(var Blocks:TPageBlocks; const Settings:TFloatPageSettings;
  var Pages:TSourcePages; TopSkipAt:TPageTopSkipLookup; out Slots:TPageSlots; out SourcePages:TSourcePages):Integer;
function PlacedLinePage(const Block:TPageBlock; Line,Pitch:Integer):Integer; inline;
function PageBlockFirstPage(const Block:TPageBlock; Pitch:Integer):Integer;
function PageBlockLastPage(const Block:TPageBlock; Pitch:Integer):Integer;
function PageSourceMap(const Blocks:TPageBlocks; const BlockPages:TSourcePages; Pitch:Integer):TSourcePages;
procedure ProjectPageBlock(var Block:TPageBlock; Pitch:Integer; const SheetTops:array of Integer; Factor:Double);
implementation
uses Classes, SysUtils, Math, TeXMacros, TeXTables, TeXDimensions, BeamerModel;
type
  TIndices=array of Integer;
  TLineReference=record Block,Line,Shrink:Integer; end;
function NextColumnFit(const Blocks:TPageBlocks; Start:Integer):Integer;
begin
  for Result:=Start to High(Blocks) do
    if Blocks[Result].Columns.Room<>Blocks[Result].Columns.Target then Exit;
  Result:=-1;
end;
function PageDesign(const Preamble,Engine:string):TPageDesign;
begin
  Result.Paper:=DocumentMeasurements(Preamble,Engine);
  with Result.Paper do begin
    Result.Width[pkBody]:=Max(80,Round(BodyWidth*PagePixelsPerPoint)+20);
    Result.Width[pkWide]:=Result.Width[pkBody];
    Result.Width[pkColumn]:=Max(80,Round(ColumnWidth*PagePixelsPerPoint)+20);
    Result.Width[pkSheet]:=Round(PaperWidth*PagePixelsPerPoint)+20;
    Result.Width[pkLandscape]:=Max(80,Round(Height*PagePixelsPerPoint)+20);
    Result.Settings:=FloatPageSettings(Preamble,Max(40,Round(Height*PagePixelsPerPoint)),
      Round(Max(PaperWidth,PaperHeight)*PagePixelsPerPoint)+24,PagePixelsPerPoint);
    { Round from the first baseline so a page sized for an exact number
      of lines does not lose the last line to two independent roundings. }
    Result.Settings.Body:=Max(40,Round(Height*PagePixelsPerPoint-Result.Settings.TopSkipRemainder));
    Result.Settings.LandscapeBody:=Max(40,Round(BodyWidth*PagePixelsPerPoint-Result.Settings.TopSkipRemainder));
  end;
end;
function PageKind(const Source:string; Slides:Boolean; var TwoColumns:Boolean):TPageKind;
var P:Integer; Cmd:string;
begin
  Result:=pkBody; P:=1; SkipTeXSpace(Source,P);
  if (P<=Length(Source)) and (Source[P]='\') then begin
    Cmd:=ReadTeXCommand(Source,P);
    if Cmd='includepdf' then Exit(pkSheet);
    if Cmd='begin' then begin
      Cmd:=ReadTeXGroup(Source,P,'{','}');
      if Cmd='landscape' then Exit(pkLandscape);
      if TwoColumns and ((Cmd='figure*') or (Cmd='table*')) then Exit(pkWide);
    end else if not Slides then case Cmd of
      'twocolumn':begin
        TwoColumns:=True; SkipTeXSpace(Source,P);
        if Copy(Source,P,1)='[' then Exit(pkWide);
      end;
      'onecolumn':TwoColumns:=False;
      'maketitle':if TwoColumns then Exit(pkWide);
    end;
  end;
  if Slides and BeamerFrameBlock(Source) then Result:=pkSheet
  else if TwoColumns then Result:=pkColumn;
end;
function PlacedLinePage(const Block:TPageBlock; Line,Pitch:Integer):Integer; inline;
begin
  Result:=Max(0,(Block.Top+Block.Lines[Line].Top+Block.Shifts[Line]+
    Ord(Block.Kind<>pkSheet)*Block.Lines[Line].InkOffset) div Max(1,Pitch))+1;
end;
function PageBlockFirstPage(const Block:TPageBlock; Pitch:Integer):Integer;
var J:Integer;
begin
  if (Length(Block.Lines)>0) and (Length(Block.Shifts)>0) then begin
    J:=Ord(Block.Lines[0].BoundaryOnly and (Length(Block.Lines)>1) and (Length(Block.Shifts)>1));
    Exit(PlacedLinePage(Block,J,Pitch));
  end;
  Result:=Max(0,Block.Top div Max(1,Pitch))+1;
end;
function PageBlockLastPage(const Block:TPageBlock; Pitch:Integer):Integer;
begin
  if Length(Block.Shifts)>0 then Exit(PlacedLinePage(Block,High(Block.Shifts),Pitch));
  Result:=PageBlockFirstPage(Block,Pitch);
end;
procedure ProjectPageBlock(var Block:TPageBlock; Pitch:Integer; const SheetTops:array of Integer; Factor:Double);
var I,Page,First,Y,Bottom:Integer;
  function Project(Position,Sheet:Integer):Integer;
  begin
    { The gap between sheets stays the same size at every zoom. }
    Result:=SheetTops[Min(High(SheetTops),Sheet)]+Round((Position-Sheet*Pitch)*Factor);
  end;
begin
  if Length(SheetTops)=0 then Exit;
  Page:=PageBlockFirstPage(Block,Pitch)-1;
  First:=Project(Block.Top,Page);
  Block.Shifts:=Copy(Block.Shifts);
  for I:=0 to High(Block.Shifts) do begin
    Page:=PlacedLinePage(Block,I,Pitch)-1;
    Y:=Block.Top+Block.Lines[I].Top+Block.Shifts[I];
    Block.Shifts[I]:=Project(Y,Page)-First-Round(Block.Lines[I].Top*Factor);
  end;
  Bottom:=Project(Block.Top+Block.Height,Page);
  Block.Top:=First; Block.Height:=Max(0,Bottom-First);
  Block.NativeHeight:=Round(Block.NativeHeight*Factor);
  ScalePageLines(Block.Lines,Factor);
end;

function PageSourceMap(const Blocks:TPageBlocks; const BlockPages:TSourcePages; Pitch:Integer):TSourcePages;
var Count,I,J,N,Page:Integer; Ordered:Boolean;
  function Less(const A,B:TSourcePage):Boolean;
  begin Result:=(A.Offset<B.Offset) or ((A.Offset=B.Offset) and (A.Page<B.Page)); end;
  procedure Add(Offset,Page:Integer);
  begin
    if Count=Length(Result) then SetLength(Result,Max(32,Count*2));
    Result[Count].Offset:=Offset; Result[Count].Page:=Page;
    if Count>0 then Ordered:=Ordered and not Less(Result[Count],Result[Count-1]); Inc(Count);
  end;
  procedure Sort(Left,Right:Integer);
  var I,J:Integer; Pivot,Swap:TSourcePage;
  begin
    I:=Left; J:=Right; Pivot:=Result[Left+(Right-Left) div 2];
    repeat
      while Less(Result[I],Pivot) do Inc(I);
      while Less(Pivot,Result[J]) do Dec(J);
      if I<=J then begin Swap:=Result[I]; Result[I]:=Result[J]; Result[J]:=Swap; Inc(I); Dec(J); end;
    until I>J;
    if Left<J then Sort(Left,J); if I<Right then Sort(I,Right);
  end;
begin
  Result:=nil; Count:=0; Ordered:=True;
  for I:=0 to Min(High(Blocks),High(BlockPages)) do begin
    Add(BlockPages[I].Offset,BlockPages[I].Page);
    for J:=0 to Min(High(Blocks[I].Lines),High(Blocks[I].Shifts)) do begin
      if (Blocks[I].Lines[J].SourceOffset<=0) or (Blocks[I].Lines[J].SourceOffset=MaxInt) then Continue;
      Page:=PlacedLinePage(Blocks[I],J,Pitch);
      Add(BlockPages[I].Offset+Blocks[I].Lines[J].SourceOffset,Page);
    end;
  end;
  if Count=0 then Exit; if not Ordered then Sort(0,Count-1); N:=1;
  { Wrapped paragraphs can cross pages. Keep their source transitions while
    folding repeated line/paragraph entries into one compact predecessor map.
    Repeated offsets (generated objects) refer to the first page of the object. }
  for I:=1 to Count-1 do begin
    if Result[I].Offset=Result[I-1].Offset then Continue;
    if Result[I].Page=Result[N-1].Page then Continue;
    Result[N]:=Result[I]; Inc(N);
  end;
  SetLength(Result,N);
end;
function FloatPageSettings(const Preamble:string; Body,Pitch:Integer; PixelsPerPoint:Double):TFloatPageSettings;
var P,Q,N,FontPoints:Integer; Command,Name,Value:string; V:Double; Format:TFormatSettings;
    Lengths:TLengthContext; Metric:TLengthMetric;
    Assignment:TLayoutLengthAssignment; Glue:TTeXGlue;
  function ReadLength(const Source:string; var Offset:Integer; out Points:Double):Boolean;
  var Space:THorizontalSpace; Glue:TTeXGlue;
  begin
    Result:=ReadVerticalSkip(Source,'vskip',Offset,Space);
    if Result then begin
      Glue:=GlueInPoints(Space,FontPoints,FontPoints*0.431); Points:=Glue.Width;
    end;
  end;
begin
  Result:=Default(TFloatPageSettings); Result.Body:=Max(1,Body); Result.Pitch:=Max(Body,Pitch);
  Result.PixelsPerPoint:=PixelsPerPoint;
  FontPoints:=DocumentFontPoints(Preamble); Lengths:=FontLengths(FontPoints);
  Lengths.Put(lmTopSkip,FontPoints); Lengths.Put(lmMaxDepth,FontPoints/2);
  Result.InTextSep:=Round(12*PixelsPerPoint); Result.TextFloatSep:=Round(20*PixelsPerPoint);
  Result.FloatSep:=Round(12*PixelsPerPoint); Result.FloatPageSep:=Round(8*PixelsPerPoint);
  Result.TopNumber:=2; Result.BottomNumber:=1; Result.TotalNumber:=3;
  Result.WideNumber:=2; Result.WideTextSep:=Result.TextFloatSep; Result.WideSep:=Result.FloatSep;
  Result.WideFraction:=0.7; Result.WidePageFraction:=0.5;
  Result.TopFraction:=0.7; Result.BottomFraction:=0.3; Result.TextFraction:=0.2; Result.FloatPageFraction:=0.5;
  Format:=DefaultFormatSettings; Format.DecimalSeparator:='.'; P:=1;
  while P<=Length(Preamble) do begin
    SkipTeXSpace(Preamble,P); if P>Length(Preamble) then Break;
    if Preamble[P]<>'\' then begin Inc(P); Continue; end;
    Q:=P; Command:=ReadTeXCommand(Preamble,P);
    if ReadLayoutLengthAssignment(Preamble,Command,P,Assignment,[llTopSkip,llMaxDepth],'',@Lengths) then begin
      if Assignment.Target=llMaxDepth then Metric:=lmMaxDepth else Metric:=lmTopSkip;
      Glue:=GlueInPoints(Assignment.Space,FontPoints,FontPoints*0.431);
      if Assignment.Add then Glue.Width:=Glue.Width+Lengths.Values[Metric]/ScaledPointsPerPoint;
      Lengths.Put(Metric,EnsureRange(Glue.Width,-16384,16384));
    end else if (Command='setcounter') or (Command='setlength') or (Command='renewcommand') then begin
      SkipTeXSpace(Preamble,P); if Copy(Preamble,P,1)='*' then Inc(P);
      SkipTeXSpace(Preamble,P);
      if Copy(Preamble,P,1)='\' then Name:='\'+ReadTeXCommand(Preamble,P) else Name:=ReadTeXGroup(Preamble,P,'{','}');
      Value:=Trim(ReadTeXGroup(Preamble,P,'{','}'));
      if Command='setcounter' then begin
        if not TryStrToInt(Value,N) then Continue; N:=EnsureRange(N,0,100);
        case Name of 'topnumber':Result.TopNumber:=N; 'bottomnumber':Result.BottomNumber:=N; 'totalnumber':Result.TotalNumber:=N;
          'dbltopnumber':Result.WideNumber:=N; end;
      end else if Command='renewcommand' then begin
        if not TryStrToFloat(Value,V,Format) then Continue; V:=EnsureRange(V,0,1);
        case Name of '\topfraction':Result.TopFraction:=V; '\bottomfraction':Result.BottomFraction:=V;
          '\textfraction':Result.TextFraction:=V; '\floatpagefraction':Result.FloatPageFraction:=V;
          '\dbltopfraction':Result.WideFraction:=V; '\dblfloatpagefraction':Result.WidePageFraction:=V; end;
      end else begin
        Q:=1; if not ReadLength(Value,Q,V) then Continue;
        N:=EnsureRange(Round(V*PixelsPerPoint),0,Body);
        case Name of '\intextsep':Result.InTextSep:=N; '\textfloatsep':Result.TextFloatSep:=N; '\floatsep':Result.FloatSep:=N;
          '\dbltextfloatsep':Result.WideTextSep:=N; '\dblfloatsep':Result.WideSep:=N; end;
      end;
    end else if ReadTeXDefinition(Preamble,Q) then P:=Q;
  end;
  V:=Lengths.Values[lmTopSkip]/ScaledPointsPerPoint*PixelsPerPoint;
  Result.TopSkip:=Round(V); Result.TopSkipRemainder:=V-Result.TopSkip;
  Result.MaxDepth:=Max(0,Round(Lengths.Values[lmMaxDepth]/ScaledPointsPerPoint*PixelsPerPoint));
end;
procedure ReadPageFloat(const Source:string; out Kind,Placement:string);
var P,Q:Integer; Command,Name:string;
begin
  Kind:=''; Placement:=''; P:=1; SkipTeXSpace(Source,P);
  if Copy(Source,P,1)<>'\' then Exit; Q:=P; Command:=ReadTeXCommand(Source,P);
  if Command<>'begin' then Exit; Name:=ReadTeXGroup(Source,P,'{','}');
  if (Name<>'figure') and (Name<>'table') and (Name<>'figure*') and (Name<>'table*') then Exit;
  SkipTeXSpace(Source,P); if Copy(Source,P,1)='[' then Placement:=ReadTeXGroup(Source,P,'[',']');
  P:=EnvironmentEnd(Source,Q,Name);
  if P>Length(Source) then begin Placement:=''; Exit; end;
  ReadTeXCommand(Source,P); ReadTeXGroup(Source,P,'{','}'); SkipTeXSpace(Source,P);
  if P<=Length(Source) then begin Placement:=''; Exit; end;
  Kind:=StringReplace(Name,'*','',[]); if Placement='' then Placement:='tbp';
  if Trim(Placement)='h' then Placement:='ht';
end;
function ArrangePageBlocks(var Blocks:TPageBlocks; const Defaults:TFloatPageSettings;
  const Sources:TSourcePages; TopSkipAt:TPageTopSkipLookup; out Slots:TPageSlots):Integer;
var Page,Cursor,TopUsed,BottomUsed,Total,LastPage,PageShrink,ShrinkStart:Integer;
    Settings:TFloatPageSettings;
    Tops,Bottoms,Heres,Pending,WidePending:TIndices;
    Text:array of TLineReference;
    I,J,K,H,Y,Gap,Base,Limit,FirstLine,LineTop,TextCount,FollowingHeight,Origin,Advance:Integer;
    Penalty:SmallInt;
    PageHasBox:Boolean;
    Space:TPageSpace;
    PreviousText:TPageTextEdges;
    GlueRemainder,NextRemainder:Double;
  function ParagraphInset(const Before,After:TPageTextEdges; const Line:TPageLine;
    Origin,DefaultInset:Integer; Carry:Boolean=False):Integer;
  var Glue:Double; Overlap:Integer;
  begin
    if Carry then NextRemainder:=0;
    Overlap:=Min(Before.EndSkip,After.StartSkip);
    if not (Before.EndsText and After.StartsText) then Exit(DefaultInset-Overlap);
    { Line.Top already includes the offset from the ink top to the drawing
      box. Keep that offset and add glue from the preceding ink bottom. }
    Result:=Line.Top-Origin+Before.EndOffset-Overlap;
    if Before.SuppressAfter or After.SuppressBefore then Exit;
    { Carry the fractional advance from the last wrapped line across
      paragraph boundaries. TeX rounds its final positions at shipout. }
    Glue:=Before.BaselineRemainder+InterlineGlue(After.Spacing,Before.EndDepth,Line.Ascent);
    if Carry then begin Glue:=Glue+GlueRemainder; NextRemainder:=Glue-Round(Glue); end;
    Inc(Result,Round(Glue));
  end;
  procedure Add(var List:TIndices; Index:Integer);
  begin SetLength(List,Length(List)+1); List[High(List)]:=Index; end;
  function Allowed(Index:Integer; Position:Char):Boolean;
  begin Result:=Pos(Position,Blocks[Index].Placement)>0; end;
  function Relaxed(Index:Integer):Boolean;
  begin Result:=Allowed(Index,'!') or Allowed(Index,'H'); end;
  function Used(const List:TIndices):Integer;
  var Index:Integer;
  begin
    Result:=0; for Index in List do Inc(Result,Blocks[Index].NativeHeight);
    if Length(List)>0 then Inc(Result,(Length(List)-1)*Settings.FloatSep+Settings.TextFloatSep);
  end;
  function SameKind(const List:TIndices; Index:Integer):Boolean;
  var Other:Integer;
  begin Result:=False; for Other in List do if Blocks[Other].FloatKind=Blocks[Index].FloatKind then Exit(True); end;
  procedure Put(Index,Position:Integer);
  begin Blocks[Index].Top:=Page*Settings.Pitch+Position; LastPage:=Max(LastPage,Page); end;
  function Reserve(Index:Integer; AtTop:Boolean):Boolean;
  var Extra,Limit,Required,OldUsed,N,R,Position:Integer; Ref:TLineReference;
  begin
    Result:=False;
    if AtTop then begin
      if not Allowed(Index,'t') or SameKind(Heres,Index) or SameKind(Bottoms,Index) then Exit;
      Limit:=Settings.TopNumber; N:=Length(Tops); OldUsed:=TopUsed;
      Extra:=Blocks[Index].NativeHeight; if N=0 then Inc(Extra,Settings.TextFloatSep) else Inc(Extra,Settings.FloatSep);
      if not Relaxed(Index) and (TopUsed+Extra-Settings.TextFloatSep>Settings.Body*Settings.TopFraction) then Exit;
    end else begin
      if not Allowed(Index,'b') then Exit;
      Limit:=Settings.BottomNumber; N:=Length(Bottoms); OldUsed:=BottomUsed;
      Extra:=Blocks[Index].NativeHeight; if N=0 then Inc(Extra,Settings.TextFloatSep) else Inc(Extra,Settings.FloatSep);
      if not Relaxed(Index) and (BottomUsed+Extra-Settings.TextFloatSep>Settings.Body*Settings.BottomFraction) then Exit;
    end;
    if not Relaxed(Index) and ((N>=Limit) or (Total>=Settings.TotalNumber)) then Exit;
    Required:=Cursor; if not Relaxed(Index) then Required:=Max(Required,TopUsed+Round(Settings.Body*Settings.TextFraction));
    if Required+BottomUsed+Extra>Settings.Body then Exit;
    if AtTop then begin
      Add(Tops,Index); TopUsed:=Slots[Page].Inset+Used(Tops); Extra:=TopUsed-OldUsed;
      for R:=0 to TextCount-1 do begin
        Ref:=Text[R]; Inc(Blocks[Ref.Block].Shifts[Ref.Line],Extra);
      end;
      for N in Heres do Inc(Blocks[N].Top,Extra);
      Inc(Cursor,Extra); Position:=Slots[Page].Inset;
      for N in Tops do begin Put(N,Position); Inc(Position,Blocks[N].NativeHeight+Settings.FloatSep); end;
    end else begin
      Add(Bottoms,Index); BottomUsed:=Used(Bottoms); Position:=Settings.Body-BottomUsed+Settings.TextFloatSep;
      for N in Bottoms do begin Put(N,Position); Inc(Position,Blocks[N].NativeHeight+Settings.FloatSep); end;
    end;
    Inc(Total); Result:=True;
  end;
  procedure StartSlot(Flush:Boolean);
  var Right:Boolean;
  begin
    Right:=Slots[Page].TwoColumns and not Slots[Page].Right and not Flush;
    Inc(Page);
    if Page=Length(Slots) then SetLength(Slots,2*Page);
    Slots[Page].Right:=Right;
    Slots[Page].Sheet:=Slots[Page-1].Sheet+Ord(not Right);
    Slots[Page].TwoColumns:=Slots[Page-1].TwoColumns;
    if Right then Slots[Page].Inset:=Slots[Page-1].Inset;
  end;
  procedure FloatPages(var Queue:TIndices; Flush,Wide:Boolean; Minimum:Double);
  var N,Index,First,Count,Height,Position,Stretch:Integer;
  begin
    First:=0;
    while First<Length(Queue) do begin
      Count:=0; Height:=0;
      for Index:=First to High(Queue) do begin
        N:=Queue[Index];
        if not Flush and not Allowed(N,'p') then Break;
        if (Count>0) and (Height+Settings.FloatPageSep+Blocks[N].NativeHeight>Settings.Body) then Break;
        if Count>0 then Inc(Height,Settings.FloatPageSep);
        Inc(Height,Blocks[N].NativeHeight); Inc(Count);
      end;
      if (Count=0) or (not Flush and (Height<Settings.Body*Minimum)) then Break;
      Stretch:=Max(0,(Settings.Body-Height) div (2*Count)); Position:=Stretch;
      for N:=First to First+Count-1 do begin
        Put(Queue[N],Position);
        Inc(Position,Blocks[Queue[N]].NativeHeight+Settings.FloatPageSep+2*Stretch);
      end;
      Inc(First,Count); StartSlot(Wide);
    end;
    if First>0 then Delete(Queue,0,First);
  end;
  procedure PlaceWideFloats(Flush:Boolean);
  var N,Count,Height:Integer;
  begin
    if (WidePending=nil) or Slots[Page].Right then Exit;
    FloatPages(WidePending,Flush,True,Settings.WidePageFraction);
    Count:=0; Height:=0;
    for N in WidePending do begin
      if not Allowed(N,'t') then Break;
      if Count>0 then Inc(Height,Settings.WideSep);
      if not Relaxed(N) and ((Count>=Settings.WideNumber) or
        (Height+Blocks[N].NativeHeight>Settings.Body*Settings.WideFraction)) then Break;
      if Height+Blocks[N].NativeHeight+Settings.WideTextSep>=Settings.Body then Break;
      Put(N,Height); Inc(Height,Blocks[N].NativeHeight); Inc(Count);
      Slots[Page].Inset:=Height+Settings.WideTextSep;
    end;
    Delete(WidePending,0,Count);
  end;
  { Distribute only the necessary compression. Each line carries the
    cumulative allowance above it since the last fixed object on the page. }
  procedure CompressGaps(Last:Integer);
  var Excess,Delta,N:Integer;
  begin
    with Blocks[I] do Excess:=Shifts[Last]-Page*Settings.Pitch+Lines[Last].PageBottom(Settings.MaxDepth)-
      Lines[Last].Top+BottomUsed-Settings.Body;
    if Excess<=0 then Exit;
    Excess:=Min(PageShrink,Excess);
    for N:=ShrinkStart to TextCount-1 do with Text[N] do begin
      Delta:=Round(Excess*(Shrink/PageShrink)); Dec(Shrink,Delta);
      Dec(Blocks[Block].Shifts[Line],Delta);
      if (Line=1) and Blocks[Block].Lines[0].BoundaryOnly then Dec(Blocks[Block].Shifts[0],Delta);
    end;
    Dec(PageShrink,Excess);
  end;
  procedure NextPage(Flush:Boolean=False; Advance:Boolean=True);
  var N:Integer; Failed:TIndices;
  begin
    if Advance or (Flush and Slots[Page].Right) then StartSlot(Flush);
    BottomUsed:=0; Total:=0; PageHasBox:=False;
    PreviousText:=Default(TPageTextEdges); GlueRemainder:=0; NextRemainder:=0;
    Tops:=nil; Bottoms:=nil; Heres:=nil; TextCount:=0; PageShrink:=0; ShrinkStart:=0;
    FloatPages(Pending,Flush,False,Settings.FloatPageFraction);
    if Flush and Slots[Page].Right then StartSlot(True);
    PlaceWideFloats(Flush);
    Cursor:=Slots[Page].Inset; TopUsed:=Cursor;
    Failed:=nil;
    for N in Pending do if SameKind(Failed,N) or not (Reserve(N,True) or Reserve(N,False)) then Add(Failed,N);
    Pending:=Failed;
  end;
  procedure Here(Index:Integer; Pinned:Boolean);
  begin
    H:=Blocks[Index].NativeHeight; Gap:=Settings.InTextSep;
    if Cursor=0 then Gap:=0;
    if Pinned and (Cursor>TopUsed) and (Cursor+H+2*Gap+BottomUsed>Settings.Body) then begin NextPage; Gap:=0; end;
    Put(Index,Cursor+Gap); Inc(Cursor,H+2*Gap); Add(Heres,Index); Inc(Total); PageHasBox:=True;
    PreviousText:=Default(TPageTextEdges); PageShrink:=0; ShrinkStart:=TextCount;
  end;
  function ResolveTopSkip(Index,Line:Integer; const Space:TPageSpace):Integer;
  var Offset,L,R,M:Integer;
  begin
    Result:=Settings.TopSkip;
    if PageHasBox or not Assigned(TopSkipAt) or (Index>=Length(Sources)) then Exit;
    Offset:=0;
    if Space.ProtectedSkip then Offset:=Space.ProtectedOffset
    else if Line>=0 then with Blocks[Index] do begin
      Offset:=Lines[Line].SourceOffset;
      L:=0; R:=Length(Contributions);
      while L<R do begin
        M:=L+(R-L) div 2;
        if Contributions[M].First<=Line then L:=M+1 else R:=M;
      end;
      if (L>0) and (Line<Contributions[L-1].After) then Offset:=Contributions[L-1].SourceOffset;
    end;
    Result:=Round(TopSkipAt(Sources[Index].Offset+Offset)*Settings.PixelsPerPoint);
  end;
  function AddSpace(const Space:TPageSpace):Integer;
  begin
    Result:=Space.Advance(not PageHasBox,ResolveTopSkip(I,-1,Space));
    Inc(Cursor,Result);
    if Space.ProtectedSkip then begin PageHasBox:=True; LastPage:=Max(LastPage,Page); end;
  end;
  function HasPageLines(Index,First:Integer):Boolean;
  begin
    with Blocks[Index] do
      Result:=(First<Length(Lines)) and ((NativeHeight>0) or
        ((Length(Spaces)>0) and (Lines[First].Bottom>Lines[First].Top)));
  end;
  procedure ApplyPageBoundary(Value:SmallInt);
  var HasPageContent:Boolean;
  begin
    if Value>PageEjectPenalty then Exit;
    HasPageContent:=PageHasBox or (Total>0) or (Slots[Page].Inset>0);
    if HasPageContent or ((Value=PageClearPenalty) and (Slots[Page].Right or (Pending<>nil) or (WidePending<>nil))) then
      NextPage(Value=PageClearPenalty,HasPageContent);
  end;
  function FollowingProtectedHeight(Index:Integer):Integer;
  var N,First,Last,EndOfBlock,Extra,Prior,LineOrigin,Inset:Integer; KeepNext:Boolean;
  begin
    Result:=0; Last:=High(Blocks[Index].Lines);
    if (Last<0) or not (Blocks[Index].Kind in [pkBody,pkColumn]) or (Blocks[Index].FloatKind<>'') then Exit;
    with Blocks[Index].Lines[Last] do begin
      if BreakPenalty<=PageEjectPenalty then Exit;
      KeepNext:=KeepWithNext or (BreakPenalty>=10000);
      EndOfBlock:=Bottom;
    end;
    Extra:=Max(0,Blocks[Index].NativeHeight-EndOfBlock)+Blocks[Index].TrailingSpace.Natural;
    Prior:=Index;
    for N:=Index+1 to High(Blocks) do begin
      if (Blocks[N].Kind<>Blocks[Index].Kind) or (Blocks[N].FloatKind<>'') or (Length(Blocks[N].Lines)=0) then Exit;
      First:=0; LineOrigin:=0;
      if Blocks[N].Lines[0].BoundaryOnly then begin
        if Blocks[N].Lines[0].BreakPenalty<=PageEjectPenalty then Exit;
        KeepNext:=KeepNext or (Blocks[N].Lines[0].BreakPenalty>=10000);
        Inc(First); LineOrigin:=Blocks[N].Lines[0].Top;
      end;
      if First=Length(Blocks[N].Lines) then Continue;
      if not KeepNext then Exit;
      Last:=First;
      while (Last<High(Blocks[N].Lines)) and (Blocks[N].Lines[Last].BreakPenalty>PageEjectPenalty) and
        (Blocks[N].Lines[Last].KeepWithNext or (Blocks[N].Lines[Last].BreakPenalty>=10000) or
        ((Blocks[N].Lines[Last].BreakPenalty>0) and (Blocks[N].NativeHeight<=Settings.Body))) do Inc(Last);
      with Blocks[N].Lines[First] do begin
        Inset:=ParagraphInset(Blocks[Prior].TextEdges,Blocks[N].TextEdges,Blocks[N].Lines[First],LineOrigin,Max(0,Top));
        Inc(Extra,Blocks[N].Lines[Last].Bottom-Top+Inset);
      end;
      if Extra+EndOfBlock-Blocks[Index].Lines[High(Blocks[Index].Lines)].Top>Settings.Body then Exit(0);
      Result:=Extra;
      if (Last<High(Blocks[N].Lines)) or (Blocks[N].Lines[Last].BreakPenalty<=PageEjectPenalty) or
        ((Blocks[N].Lines[Last].BreakPenalty<10000) and
         not Blocks[N].Lines[Last].KeepWithNext) then Exit;
      Inc(Extra,Max(0,Blocks[N].NativeHeight-Blocks[N].Lines[Last].Bottom)+Blocks[N].TrailingSpace.Natural);
      Prior:=N;
    end;
  end;
begin
  GlueRemainder:=0; NextRemainder:=0; Settings:=Defaults; Slots:=nil; SetLength(Slots,16);
  Page:=0; Cursor:=0; TopUsed:=0; BottomUsed:=0; Total:=0; LastPage:=0; Text:=nil; TextCount:=0; PageHasBox:=False;
  PageShrink:=0; ShrinkStart:=0;
  PreviousText:=Default(TPageTextEdges);
  for I:=0 to High(Blocks) do begin
    Blocks[I].Columns.Target:=Blocks[I].Columns.Room;
    Blocks[I].Top:=0; Blocks[I].Height:=Blocks[I].NativeHeight; SetLength(Blocks[I].Shifts,Length(Blocks[I].Lines));
    if (Blocks[I].Kind in [pkColumn,pkWide])<>Slots[Page].TwoColumns then begin
      ApplyPageBoundary(PageClearPenalty);
      Slots[Page].TwoColumns:=Blocks[I].Kind in [pkColumn,pkWide];
    end;
    if (Blocks[I].Kind=pkLandscape) or ((I>0) and (Blocks[I-1].Kind=pkLandscape)) then begin
      ApplyPageBoundary(PageClearPenalty);
      Settings.Body:=Defaults.Body;
      if (Blocks[I].Kind=pkLandscape) and (Defaults.LandscapeBody>0) then Settings.Body:=Defaults.LandscapeBody;
    end;
    FirstLine:=0; Origin:=0;
    if (Length(Blocks[I].Lines)>0) and Blocks[I].Lines[0].BoundaryOnly then begin
      Origin:=Blocks[I].Lines[0].Top;
      AddSpace(PageSpaceBefore(Blocks[I].Spaces,0));
      ApplyPageBoundary(Blocks[I].Lines[0].BreakPenalty); Inc(FirstLine);
    end;
    if ((FirstLine>0) or (Blocks[I].NativeHeight=0)) and not HasPageLines(I,FirstLine) then begin
      for J:=0 to High(Blocks[I].Shifts) do Blocks[I].Shifts[J]:=0;
      Blocks[I].Top:=Page*Settings.Pitch+Cursor-Origin;
      Blocks[I].Height:=Max(0,AddSpace(Blocks[I].TrailingSpace));
      PreviousText.SuppressAfter:=PreviousText.SuppressAfter or Blocks[I].TextEdges.SuppressAfter;
      Continue;
    end;
    if (Blocks[I].Kind=pkSheet) and (Length(Blocks[I].Lines)>0) then begin
      { pdfpages ships complete sheets after flushing preceding text/floats. }
      ApplyPageBoundary(PageClearPenalty);
      if FirstLine>0 then Blocks[I].Shifts[0]:=Page*Settings.Pitch;
      for J:=FirstLine to High(Blocks[I].Lines) do begin
        Blocks[I].Shifts[J]:=Page*Settings.Pitch; LastPage:=Max(LastPage,Page); NextPage;
      end;
      Continue;
    end;
    if Blocks[I].Kind=pkWide then begin
      { The two-column output routine queues wide floats for a later sheet.
        A spanning title immediately reserves space above both columns. }
      if (Blocks[I].FloatKind<>'') and not Allowed(I,'H') then begin
        Add(WidePending,I); Continue;
      end;
      if PageHasBox or (Total>0) or Slots[Page].Right then ApplyPageBoundary(PageClearPenalty);
      Put(I,Cursor);
      Inc(Cursor,Blocks[I].NativeHeight+Blocks[I].TrailingSpace.Natural);
      if Blocks[I].FloatKind<>'' then Inc(Cursor,Settings.WideTextSep);
      Slots[Page].Inset:=Cursor; TopUsed:=Cursor;
      Continue;
    end;
    if Blocks[I].FloatKind<>'' then begin
      if Allowed(I,'H') then Here(I,True)
      else if SameKind(Pending,I) then Add(Pending,I)
      else if Allowed(I,'h') and (Relaxed(I) or (Total<Settings.TotalNumber)) and
        (Max(Cursor,TopUsed+Ord(not Relaxed(I))*Round(Settings.Body*Settings.TextFraction))+
         Blocks[I].NativeHeight+2*Settings.InTextSep+BottomUsed<=Settings.Body) then Here(I,False)
      else if not (Reserve(I,True) or Reserve(I,False)) then Add(Pending,I);
      Continue;
    end;
    Penalty:=0;
    if Length(Blocks[I].Lines)=0 then begin
      if (Cursor>TopUsed) and (Cursor+Blocks[I].NativeHeight+BottomUsed>Settings.Body) then NextPage;
      Blocks[I].Top:=Page*Settings.Pitch+Cursor; Inc(Cursor,Blocks[I].Height); LastPage:=Max(LastPage,Page);
      PageHasBox:=True; PreviousText:=Default(TPageTextEdges); PageShrink:=0; ShrinkStart:=TextCount;
    end;
    J:=FirstLine; FollowingHeight:=FollowingProtectedHeight(I);
    while J<Length(Blocks[I].Lines) do begin
      LineTop:=Blocks[I].Lines[J].Top;
      Space:=PageSpaceBefore(Blocks[I].Spaces,J);
      Y:=PageLineInset(Blocks[I].Lines[J],Space,Origin,ResolveTopSkip(I,J,Space),J=FirstLine,not PageHasBox);
      if J=FirstLine then Y:=ParagraphInset(PreviousText,Blocks[I].TextEdges,Blocks[I].Lines[J],Origin,Y,True);
      Inc(Y,Cursor);
      if J=FirstLine then with Blocks[I].Columns do if (Room>0) and (Target=Room) then begin
        if PageHasBox and (Settings.Body-BottomUsed-Cursor<Minimum) then begin NextPage; Continue; end;
        H:=Settings.Body-BottomUsed-Y-(Top-LineTop);
        if (H>0) and (H<Extent) then Target:=H;
      end;
      if PageHasBox and (J=FirstLine) then begin
        Inc(PageShrink,PreviousText.EndShrink);
        if PreviousText.EndSkip=0 then Inc(PageShrink,Blocks[I].TextEdges.StartShrink);
      end;
      Limit:=PlacePageSlice(Blocks[I].Lines,Blocks[I].Shifts,Page*Settings.Pitch+Y-LineTop,
        J,Settings.Body-BottomUsed-Y+PageShrink,Settings.Body,
        PageHasBox or (TopUsed>0) or (BottomUsed>0),FollowingHeight,Settings.MaxDepth);
      if Limit=J then begin NextPage; Continue; end;
      if J=FirstLine then begin
        if FirstLine>0 then Blocks[I].Shifts[0]:=Page*Settings.Pitch+Y+Origin-LineTop;
        { Store the local correction until the absolute line positions are normalized. }
        with Space do if Natural<>0 then
          Blocks[I].Top:=LineTop-Max(0,LineTop-Origin-Ord(not PageHasBox)*Discardable);
      end;
      for K:=J to Limit-1 do begin
        Inc(Blocks[I].Shifts[K],Blocks[I].Lines[K].Top);
        if TextCount=Length(Text) then SetLength(Text,Max(32,TextCount*2));
        Text[TextCount].Block:=I; Text[TextCount].Line:=K; Text[TextCount].Shrink:=PageShrink; Inc(TextCount);
      end;
      if PageShrink>0 then CompressGaps(Limit-1);
      with Blocks[I] do Cursor:=Shifts[Limit-1]-Page*Settings.Pitch+Max(1,Lines[Limit-1].Bottom-Lines[Limit-1].Top);
      LastPage:=Max(LastPage,Page); PageHasBox:=True;
      Penalty:=Blocks[I].Lines[Limit-1].BreakPenalty;
      J:=Limit; if J<Length(Blocks[I].Lines) then NextPage(Penalty=PageClearPenalty);
    end;
    if J>0 then Inc(Cursor,Max(0,Blocks[I].NativeHeight-Blocks[I].Lines[J-1].Bottom));
    if J>FirstLine then begin
      PreviousText:=Blocks[I].TextEdges;
      GlueRemainder:=NextRemainder;
    end;
    ApplyPageBoundary(Penalty);
    Advance:=AddSpace(Blocks[I].TrailingSpace);
    if Penalty>PageEjectPenalty then Inc(Blocks[I].Height,Advance);
  end;
  if (Pending<>nil) or (WidePending<>nil) then ApplyPageBoundary(PageClearPenalty);
  for I:=0 to High(Blocks) do begin
    if (Blocks[I].FloatKind<>'') or (Blocks[I].Kind=pkWide) then begin
      for J:=0 to High(Blocks[I].Shifts) do Blocks[I].Shifts[J]:=0;
    end else if (Length(Blocks[I].Lines)>0) and HasPageLines(I,Ord(Blocks[I].Lines[0].BoundaryOnly)) then begin
      Inc(Blocks[I].Top,Blocks[I].Shifts[0]-Blocks[I].Lines[0].Top); Base:=Blocks[I].Top;
      for J:=0 to High(Blocks[I].Shifts) do Dec(Blocks[I].Shifts[J],Base+Blocks[I].Lines[J].Top);
      Inc(Blocks[I].Height,Blocks[I].Shifts[High(Blocks[I].Shifts)]);
      Blocks[I].Height:=Max(Blocks[I].Height,Blocks[I].Lines[High(Blocks[I].Lines)].Bottom+Blocks[I].Shifts[High(Blocks[I].Shifts)]);
    end;
  end;
  SetLength(Slots,LastPage+1);
  Result:=Slots[LastPage].Sheet+1;
end;
function LayoutPageBlocks(var Blocks:TPageBlocks; const Defaults:TFloatPageSettings;
  const Sources:TSourcePages; TopSkipAt:TPageTopSkipLookup):Integer;
var Slots:TPageSlots;
begin
  Result:=ArrangePageBlocks(Blocks,Defaults,Sources,TopSkipAt,Slots);
end;
function LayoutDocumentPages(var Blocks:TPageBlocks; const Settings:TFloatPageSettings;
  var Pages:TSourcePages; TopSkipAt:TPageTopSkipLookup; out Slots:TPageSlots; out SourcePages:TSourcePages):Integer;
var I:Integer;
  procedure MapSheets(var Entries:TSourcePages);
  var J,N:Integer;
  begin
    N:=0;
    for J:=0 to High(Entries) do begin
      Entries[J].Page:=Slots[EnsureRange(Entries[J].Page-1,0,High(Slots))].Sheet+1;
      if (N>0) and (Entries[J].Page=Entries[N-1].Page) then Continue;
      Entries[N]:=Entries[J]; Inc(N);
    end;
    SetLength(Entries,N);
  end;
begin
  Result:=ArrangePageBlocks(Blocks,Settings,Pages,TopSkipAt,Slots);
  for I:=0 to High(Blocks) do Pages[I].Page:=PageBlockFirstPage(Blocks[I],Settings.Pitch);
  SourcePages:=PageSourceMap(Blocks,Pages,Settings.Pitch);
  if Length(Slots)=Result then Exit;
  MapSheets(SourcePages);
  for I:=0 to High(Pages) do Pages[I].Page:=Slots[EnsureRange(Pages[I].Page-1,0,High(Slots))].Sheet+1;
end;
end.
