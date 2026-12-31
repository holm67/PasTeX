unit TeXDocumentMetrics;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXDimensions;
const PreviewBorderPoints=6;
type
  TDocumentMeasurements=record
    PaperWidth,PaperHeight,Left,Top,Width,Height:Double;
    Lengths:TLengthContext;
    TwoColumns:Boolean;
    BodyWidth,ColumnWidth,ColumnRule,MultiColumnSep,PreMultiColumns:Double;
  end;
  TParskipOptions=record Skip,Fill,Indent:string; end;
procedure ReadParskipOptions(const Text:string; var Options:TParskipOptions);
procedure DocumentClassOptions(const Preamble:string; out Options,Name:string);
function DocumentClassParagraphIndent(const Source:string; TextPoints:Double=0; const Engine:string=''):Double;
function DocumentMeasurements(const Preamble:string; const Engine:string=''):TDocumentMeasurements;
function DocumentTextWidth(const Preamble:string):Double;
function DocumentFontPoints(const Preamble:string):Integer;
procedure ClassPageSkips(Book:Boolean; Points:Integer; out HeadHeight,HeadSep,FootSkip:Double);
function ClassBaseline(Points:Integer):Double;
procedure ClassFontUnits(BaseSize:Integer; const Engine:string; out Em,Ex:Double);
function DocumentPreviewWidth(const Preamble:string; Zoom:Double=1):Integer;
function DocumentUsesCTeX(const Source:string):Boolean;
function CTeXHeadings(const Options:string; ByDefault:Boolean):Boolean;
function CTeXChineseScheme(const Options:string):Boolean;
procedure DocumentPaperSize(const Preamble:string; out Width,Height:Double);
procedure DocumentPageArea(const Preamble:string; out Left,Top,Width,Height:Double);
procedure DocumentMarginNote(const Source:string; Page:Integer; out Width,Separation,Push:Double; out LeftSide:Boolean);
procedure DocumentMarginExtent(const Source:string; out Left,Right:Double);
implementation
uses SysUtils, Math, TeXMacros, BeamerModel;
procedure DocumentClassOptions(const Preamble:string; out Options,Name:string);
var P:Integer;
begin
  Options:=''; Name:='article';
  P:=TeXHeader(Preamble,True).ClassAt; if P=0 then Exit;
  Inc(P,Length('\documentclass'));
  ReadPackageDeclaration(Preamble,P,Options,Name);
end;
procedure DocumentMarginNote(const Source:string; Page:Integer; out Width,Separation,Push:Double; out LeftSide:Boolean);
var Options,Name,Header,Command,Key,Value:string; P:Integer; Paper,Height,Text,Points:Double; TwoSided:Boolean; PageInfo:TDocumentMeasurements;
begin
  DocumentClassOptions(Source,Options,Name); Header:='\documentclass['+Options+']{'+Name+'}';
  PageInfo:=DocumentMeasurements(Header); Paper:=PageInfo.PaperWidth; Height:=PageInfo.PaperHeight; Text:=PageInfo.Lengths.Values[lmTextWidth]/ScaledPointsPerPoint;
  TwoSided:=(Pos('twoside',Options)>0) or ((Pos('book',Name)>0) and (Pos('oneside',Options)=0));
  Separation:=10;
  if not TeXListContains(Options,'twocolumn') then begin
    if Pos('book',Name)>0 then Separation:=7 else if DocumentFontPoints(Header)=10 then Separation:=11;
  end;
  Push:=5; if TeXListContains(Options,'12pt') then Push:=7;
  if TwoSided then Width:=0.6*(Paper-Text)-Separation-0.4*72.27
  else Width:=0.5*(Paper-Text)-Separation-0.8*72.27;
  Width:=Max(1,Trunc(Min(2*72.27,Width))); LeftSide:=TwoSided and not Odd(Max(1,Page)); P:=1;
  while NextTeXCommand(Source,P,Command) do begin
    if Command='reversemarginpar' then LeftSide:=not (TwoSided and not Odd(Max(1,Page)))
    else if Command='normalmarginpar' then LeftSide:=TwoSided and not Odd(Max(1,Page))
    else if (Command='setlength') or (Command='addtolength') then begin
      SkipTeXSpace(Source,P); if Copy(Source,P,1)='{' then Key:=ReadTeXGroup(Source,P,'{','}') else Key:='\'+ReadTeXCommand(Source,P);
      Value:=ReadTeXGroup(Source,P,'{','}');
      PageInfo.Lengths.Put(lmMarginWidth,Width); PageInfo.Lengths.Put(lmMarginSep,Separation);
      PageInfo.Lengths.Put(lmMarginPush,Push);
      if not TryTeXLength(Value,PageInfo.Lengths,Points) then Continue;
      case Key of
        '\marginparwidth':if Command='setlength' then Width:=Points else Width:=Width+Points;
        '\marginparsep':if Command='setlength' then Separation:=Points else Separation:=Separation+Points;
        '\marginparpush':if Command='setlength' then Push:=Points else Push:=Push+Points;
      end;
    end;
  end;
  Width:=EnsureRange(Width,1,Paper); Separation:=EnsureRange(Separation,0,Paper); Push:=EnsureRange(Push,0,Height);
end;
const Inch=4736286/65536;
procedure ClassPageSkips(Book:Boolean; Points:Integer; out HeadHeight,HeadSep,FootSkip:Double);
begin
  HeadHeight:=12; HeadSep:=25; FootSkip:=30;
  if Book then begin
    if Points=10 then HeadSep:=0.25*Inch else HeadSep:=0.275*Inch;
    if Points=10 then FootSkip:=0.35*Inch else if Points=11 then FootSkip:=0.38*Inch;
  end;
end;
function ClassFontPoints(const Options,Name:string):Integer;
begin
  { CTeX passes its size choice to the underlying standard class. }
  if (Pos('ctex',Name)=1) and (TeXListContains(Options,'cs4size') or
    TeXListContains(StringReplace(Options,' ','',[rfReplaceAll]),'zihao=-4')) then Exit(12);
  if TeXListContains(Options,'12pt') then Exit(12);
  if TeXListContains(Options,'11pt') then Exit(11);
  Result:=10;
end;
function DocumentFontPoints(const Preamble:string):Integer;
var Options,Name:string; Slides:TBeamerSettings;
begin
  Slides:=BeamerSettings(Preamble); if Slides.Enabled then Exit(Slides.FontPoints);
  DocumentClassOptions(Preamble,Options,Name); Result:=ClassFontPoints(Options,Name);
end;
procedure DocumentMarginExtent(const Source:string; out Left,Right:Double);
var P,Q,I:Integer; Name,Value,Optional,Header:string; Width,Separation,Push:Double; Side:Boolean;
begin
  Left:=0; Right:=0; P:=1;
  while NextTeXCommand(Source,P,Name,@Q) do begin
    if Name<>'marginpar' then Continue;
    Optional:=ReadTeXGroup(Source,P,'[',']'); Value:=ReadTeXGroup(Source,P,'{','}');
    if (Trim(Value)='') and (Trim(Optional)='') then Continue;
    Header:=Copy(Source,1,Q-1);
    for I:=1 to 2 do begin
      DocumentMarginNote(Header,I,Width,Separation,Push,Side);
      if Side then Left:=Max(Left,Width+Separation) else Right:=Max(Right,Width+Separation);
    end;
  end;
end;
procedure ReadParskipOptions(const Text:string; var Options:TParskipOptions);
var P:Integer; Key,Value:string; HasValue:Boolean;
begin
  P:=1;
  while P<=Length(Text) do begin
    HasValue:=SplitTeXOption(NextTeXListItem(Text,P),Key,Value);
    case Key of
      'skip':Options.Skip:=Value;
      'parfill':begin Options.Fill:=Value; if not HasValue then Options.Fill:='30pt'; end;
      'indent':begin Options.Indent:=Value; if not HasValue then Options.Indent:='\parindent'; end;
    end;
  end;
end;
function ClassBaseline(Points:Integer):Double;
begin
  case Points of
    11:Result:=13.6;
    12:Result:=14.5;
  else if Points>0 then Result:=Points*1.2 else Result:=12; end;
end;
procedure ClassFontUnits(BaseSize:Integer; const Engine:string; out Em,Ex:Double);
const
  { Computer Modern \fontdimen6 and \fontdimen5 in scaled points.
    The 11pt class uses cmr10 at 10.95pt. Unicode engines use Latin Modern. }
  RomanEm:array[10..12] of Integer=(655361,717621,770040);
  RomanEx:array[10..12] of Integer=(282168,308974,338603);
begin
  if (Engine='xelatex') or (Engine='lualatex') then begin
    Em:=BaseSize; if BaseSize=11 then Em:=10.95;
    Ex:=Em*0.431;
  end else begin
    Em:=RomanEm[BaseSize]/ScaledPointsPerPoint; Ex:=RomanEx[BaseSize]/ScaledPointsPerPoint;
  end;
end;
function ClassIndent(BaseSize:Integer; Em:Double; TwoColumns:Boolean):Double;
begin
  if TwoColumns then Exit(Em);
  case BaseSize of
    11:Result:=17;
    12:Result:=1.5*Em;
    else Result:=15;
  end;
end;
function DocumentClassParagraphIndent(const Source:string; TextPoints:Double; const Engine:string):Double;
var BaseSize:Integer; Options,ClassName:string; Em,Ex:Double;
begin
  DocumentClassOptions(Source,Options,ClassName);
  if (ClassName='beamer') or (ClassName='ctexbeamer') then Exit(0);
  BaseSize:=ClassFontPoints(Options,ClassName); ClassFontUnits(BaseSize,Engine,Em,Ex);
  if (TextPoints>0) and (Abs(TextPoints-BaseSize)>0.1) then Em:=TextPoints;
  Result:=ClassIndent(BaseSize,Em,TeXListContains(Options,'twocolumn'));
end;
function CTeXHeadings(const Options:string; ByDefault:Boolean):Boolean;
var P:Integer; Key,Value:string;
begin
  Result:=ByDefault; P:=1;
  while P<=Length(Options) do begin
    SplitTeXOption(NextTeXListItem(Options,P),Key,Value);
    if Key='heading' then Result:=Value<>'false';
  end;
end;
function CTeXChineseScheme(const Options:string):Boolean;
var P:Integer; Key,Value:string;
begin
  Result:=True; P:=1;
  while P<=Length(Options) do begin
    SplitTeXOption(NextTeXListItem(Options,P),Key,Value);
    case Key of
      'nocap':Result:=False;
      'scheme':Result:=Value<>'plain';
    end;
  end;
end;
function DocumentUsesCTeX(const Source:string):Boolean;
var P:Integer; Item:TTeXPreambleItem;
begin
  Result:=False; if Pos('ctex',Source)=0 then Exit;
  P:=1;
  while NextPreambleItem(Source,P,Item) do
    if Item.Name='begin' then Break
    else if Item.Name='documentclass' then begin
      if Pos('ctex',Trim(StripTeXComments(Item.Argument)))=1 then Exit(True);
    end else if IsPackageCommand(Item.Name) and TeXListContains(StripTeXComments(Item.Argument),'ctex') then Exit(True);
end;
type
  TAxisLayout=record
    First,Last,Body,Scale,Ratio:Double;
    HasRatio:Boolean;
  end;

procedure ResolveAxis(const Axis:TAxisLayout; Paper:Double; out Margin,Body:Double);
var Other:Double;
begin
  Margin:=Axis.First; Other:=Axis.Last; Body:=Axis.Body;
  if (Margin>=0) and (Other>=0) then begin Body:=Paper-Margin-Other; Exit; end;
  if Body<=0 then begin
    Body:=Trunc(Paper*Round(Axis.Scale*ScaledPointsPerPoint))/ScaledPointsPerPoint;
    if Margin>=0 then begin
      if Axis.HasRatio then Other:=Margin*(1-Axis.Ratio)/Axis.Ratio
      else Other:=(Paper-Body)*(1-Axis.Ratio);
      Body:=Paper-Margin-Other;
    end else if Other>=0 then begin
      if Axis.HasRatio then Margin:=Other*Axis.Ratio/(1-Axis.Ratio)
      else Margin:=(Paper-Body)*Axis.Ratio;
      Body:=Paper-Margin-Other;
    end;
  end;
  if Margin<0 then begin
    if Other>=0 then Margin:=Paper-Body-Other else Margin:=(Paper-Body)*Axis.Ratio;
  end;
end;

function DocumentMeasurements(const Preamble:string; const Engine:string):TDocumentMeasurements;
const DefaultAxis:TAxisLayout=(First:-1;Last:-1;Body:-1;Scale:0.7;Ratio:0.4;HasRatio:False);
var Options,Name,Cmd,Value,Target:string; P,FontPoints:Integer;
    HeadHeight,HeadSep,FootSkip,Binding,Baseline,ColumnSep,V:Double;
    TwoColumns,TwoSided,Book,Landscape,SwapPaper,IncludeHead,IncludeFoot:Boolean;
    H,Y:TAxisLayout; Slides:TBeamerSettings; Em,Ex:Double;
    C:TLengthContext;
  procedure SetOrientation(NewLandscape:Boolean);
  begin
    if Landscape<>NewLandscape then SwapPaper:=not SwapPaper;
    Landscape:=NewLandscape;
  end;
  procedure PaperOption(const Option:string);
  const
    Edges:array['a'..'d',0..7] of Integer=(
      (1189,841,594,420,297,210,148,105), (1414,1000,707,500,353,250,176,125),
      (1297,917,648,458,324,229,162,114), (1456,1030,728,515,364,257,182,128));
    ANSI:array[0..5] of Double=(8.5,11,17,22,34,44);
  var Series:Char; N:Integer; Key:string;
    procedure Paper(Width,Height,UnitSize:Double);
    begin
      Result.PaperWidth:=Trunc(Width*UnitSize*ScaledPointsPerPoint)/ScaledPointsPerPoint;
      Result.PaperHeight:=Trunc(Height*UnitSize*ScaledPointsPerPoint)/ScaledPointsPerPoint;
      SwapPaper:=Landscape;
    end;
  begin
    Key:=Option; if (Length(Key)>=5) and (Copy(Key,Length(Key)-4,5)='paper') then SetLength(Key,Length(Key)-5);
    if (Length(Key)>=2) and (Key[1] in ['a'..'c']) and (Key[2] in ['0'..'6']) then begin
      N:=Ord(Key[2])-Ord('0'); Series:=Key[1];
      if (Series='b') and (Copy(Key,3,MaxInt)='j') then Series:='d' else if Length(Key)<>2 then Exit;
      Paper(Edges[Series,N+1],Edges[Series,N],72.27/25.4);
    end else if (Length(Key)=5) and (Copy(Key,1,4)='ansi') and (Key[5] in ['a'..'e']) then begin
      N:=Ord(Key[5])-Ord('a'); Paper(ANSI[N],ANSI[N+1],72.27);
    end else case Key of
      'letter':Paper(8.5,11,72.27);
      'legal':Paper(8.5,14,72.27);
      'executive':Paper(7.25,10.5,72.27);
      'screen':Paper(225,180,72.27/25.4);
      'twocolumn':TwoColumns:=True;
      'onecolumn':TwoColumns:=False;
      'twoside':TwoSided:=True;
      'oneside':TwoSided:=False;
      'landscape':SetOrientation(True);
      'portrait':SetOrientation(False);
    end;
  end;
  procedure OrientPaper;
  var Temp:Double;
  begin
    if not SwapPaper then Exit;
    Temp:=Result.PaperWidth; Result.PaperWidth:=Result.PaperHeight; Result.PaperHeight:=Temp;
  end;
  procedure UpdateLengths;
  begin
    C.SetWidth(Result.Width); C.Put(lmTextHeight,Result.Height);
    C.Put(lmPaperWidth,Result.PaperWidth); C.Put(lmPaperHeight,Result.PaperHeight);
    C.Put(lmColumnSep,ColumnSep); C.Put(lmBaseline,Baseline); C.Put(lmTopSkip,FontPoints);
  end;
  procedure SetRatio(var Axis:TAxisLayout; const Text:string);
  var K,A,B:Integer;
  begin
    K:=Pos(':',Text);
    if (K>1) and TryStrToInt(Copy(Text,1,K-1),A) and TryStrToInt(Copy(Text,K+1,MaxInt),B)
       and (A>0) and (B>0) then begin Axis.Ratio:=A/(Int64(A)+B); Axis.HasRatio:=True; end;
  end;
  procedure Geometry(const Text:string);
  var K,J,E:Integer; Key,A,B:string; X1,X2:Double; Enabled:Boolean;
  begin
    { Geometry applies orientation once, after resolving the paper dimensions. }
    OrientPaper;
    K:=1;
    while K<=Length(Text) do begin
      SplitTeXOption(NextTeXListItem(Text,K),Key,A);
      Enabled:=A<>'false';
      case Key of
        'paper','papername':PaperOption(A);
        'landscape':SetOrientation(Enabled);
        'portrait':SetOrientation(not Enabled);
        'includehead':IncludeHead:=Enabled;
        'includefoot':IncludeFoot:=Enabled;
        'includeheadfoot':begin IncludeHead:=Enabled; IncludeFoot:=Enabled; end;
        'centering','hcentering','vcentering':begin
          if Key<>'vcentering' then SetRatio(H,'1:1');
          if Key<>'hcentering' then SetRatio(Y,'1:1');
        end;
        else if A='' then PaperOption(Key);
      end;
      if A='' then Continue;
      J:=TopLevelDelimiter(A,',');
      if J>0 then begin B:=Trim(Copy(A,J+1,MaxInt)); A:=Trim(Copy(A,1,J-1)); end else B:=A;
      if (Key='marginratio') or (Key='ratio') or (Key='hmarginratio') then SetRatio(H,A);
      if (Key='marginratio') or (Key='ratio') or (Key='vmarginratio') then SetRatio(Y,B);
      if (Key='scale') or (Key='hscale') or (Key='vscale') then begin
        Val(A,X1,E); if (E=0) and (X1>0) and (X1<=1) and (Key<>'vscale') then H.Scale:=X1;
        Val(B,X2,E); if (E=0) and (X2>0) and (X2<=1) and (Key<>'hscale') then Y.Scale:=X2;
        Continue;
      end;
      if not TryTeXLength(A,C,X1) or (X1<0) then Continue;
      X2:=X1; if J>0 then X2:=TeXLength(B,C,X1);
      case Key of
        'paperwidth':if X1>0 then Result.PaperWidth:=X1;
        'paperheight':if X1>0 then Result.PaperHeight:=X1;
        'papersize':if (X1>0) and (X2>0) then begin Result.PaperWidth:=X1; Result.PaperHeight:=X2; end;
        'textwidth','width':H.Body:=X1;
        'textheight','height':Y.Body:=X1;
        'total','body','text':begin H.Body:=X1; if J>0 then Y.Body:=X2; end;
        'margin':begin H.First:=X1; H.Last:=X1; Y.First:=X2; Y.Last:=X2; end;
        'hmargin':begin H.First:=X1; H.Last:=X2; end;
        'vmargin':begin Y.First:=X1; Y.Last:=X2; end;
        'left','lmargin','inner':H.First:=X1;
        'right','rmargin','outer':H.Last:=X1;
        'top','tmargin':Y.First:=X1;
        'bottom','bmargin':Y.Last:=X1;
        'bindingoffset':Binding:=X1;
        'headheight','head':HeadHeight:=X1;
        'headsep':HeadSep:=X1;
        'footskip','foot':FootSkip:=X1;
        'columnsep':ColumnSep:=X1;
      end;
    end;
    OrientPaper;
    ResolveAxis(H,Result.PaperWidth-Binding,Result.Left,Result.Width);
    Result.Left:=Result.Left+Binding;
    ResolveAxis(Y,Result.PaperHeight,Result.Top,Result.Height);
    if IncludeHead then begin
      Result.Top:=Result.Top+HeadHeight+HeadSep; Result.Height:=Result.Height-HeadHeight-HeadSep;
    end;
    if IncludeFoot then Result.Height:=Result.Height-FootSkip;
    UpdateLengths;
  end;
  procedure AssignLength(var Target:Double);
  begin
    if Cmd='addtolength' then Target:=Target+V else Target:=V;
  end;
begin
  Result:=Default(TDocumentMeasurements);
  Slides:=BeamerSettings(Preamble);
  if Slides.Enabled then begin
    Result.PaperWidth:=Slides.PaperWidth; Result.PaperHeight:=Slides.PaperHeight;
    Result.Left:=Slides.LeftMargin; Result.Width:=Max(1,Slides.PaperWidth-Slides.LeftMargin-Slides.RightMargin);
    Result.Height:=Slides.PaperHeight; FontPoints:=Slides.FontPoints; Baseline:=1.2*FontPoints;
    C:=FontLengths(FontPoints); C.Put(lmParIndent,0); C.Put(lmParSkip,0);
    Result.BodyWidth:=Result.Width; Result.ColumnWidth:=Result.Width;
    ColumnSep:=10; UpdateLengths; Result.Lengths:=C; Exit;
  end;
  DocumentClassOptions(Preamble,Options,Name); FontPoints:=ClassFontPoints(Options,Name);
  Result.MultiColumnSep:=12; Result.PreMultiColumns:=50;
  Book:=(Name='book') or (Name='ctexbook'); TwoSided:=Book; TwoColumns:=False;
  IncludeHead:=False; IncludeFoot:=False; Landscape:=False; SwapPaper:=False; Binding:=0; ColumnSep:=10;
  PaperOption('letterpaper');
  P:=1; while P<=Length(Options) do PaperOption(NextTeXListItem(Options,P));
  OrientPaper; SwapPaper:=False; H:=DefaultAxis; Y:=DefaultAxis; if not TwoSided then H.Ratio:=0.5;
  ClassPageSkips(Book,FontPoints,HeadHeight,HeadSep,FootSkip);
  Baseline:=ClassBaseline(FontPoints);
  case FontPoints of
    11:Result.Width:=360;
    12:Result.Width:=390;
  else Result.Width:=345; end;
  if TwoColumns then Result.Width:=2*Result.Width;
  Result.Width:=Trunc(Min(Result.Width,Result.PaperWidth-2*Inch));
  Result.Height:=Trunc((Result.PaperHeight-3.5*Inch)/Baseline)*Baseline+FontPoints;
  Result.Left:=Inch+Trunc((Result.PaperWidth-Result.Width)*H.Ratio-Inch);
  Result.Top:=Inch+HeadHeight+HeadSep+Trunc((Result.PaperHeight-2*Inch-HeadHeight-HeadSep-Result.Height-FootSkip)/2);
  ClassFontUnits(FontPoints,Engine,Em,Ex);
  C:=FontLengths(Em); C.BaseSize:=FontPoints; C.Put(lmEx,Ex); C.Put(lmParSkip,0);
  C.Put(lmParIndent,ClassIndent(FontPoints,Em,TwoColumns)); UpdateLengths;
  P:=1;
  while NextTeXCommand(Preamble,P,Cmd) do begin
    case Cmd of
      'begin':if ReadTeXGroup(Preamble,P,'{','}')='document' then Break;
      'usepackage','RequirePackage':begin
        Options:=ReadTeXGroup(Preamble,P,'[',']');
        if TeXListContains(ReadTeXGroup(Preamble,P,'{','}'),'geometry') then Geometry(Options);
      end;
      'geometry':Geometry(ReadTeXGroup(Preamble,P,'{','}'));
      'setlength','addtolength':begin
        SkipTeXSpace(Preamble,P);
        if Copy(Preamble,P,1)='{' then Target:=Trim(ReadTeXGroup(Preamble,P,'{','}'))
        else Target:='\'+ReadTeXCommand(Preamble,P);
        Value:=ReadTeXGroup(Preamble,P,'{','}');
        if not TryTeXLength(Value,C,V) then Continue;
        case Target of
          '\textwidth':AssignLength(Result.Width);
          '\textheight':AssignLength(Result.Height);
          '\columnsep':AssignLength(ColumnSep);
          '\columnseprule':AssignLength(Result.ColumnRule);
          '\multicolsep':AssignLength(Result.MultiColumnSep);
          '\premulticols':AssignLength(Result.PreMultiColumns);
          '\paperwidth':AssignLength(Result.PaperWidth);
          '\paperheight':AssignLength(Result.PaperHeight);
        end;
        UpdateLengths;
      end;
    end;
  end;
  Result.PaperWidth:=EnsureRange(Result.PaperWidth,36,16383); Result.PaperHeight:=EnsureRange(Result.PaperHeight,36,16383);
  Result.Width:=EnsureRange(Result.Width,20,4000); Result.Height:=EnsureRange(Result.Height,36,Result.PaperHeight);
  Result.Left:=EnsureRange(Result.Left,0,Result.PaperWidth); Result.Top:=EnsureRange(Result.Top,0,Result.PaperHeight);
  ColumnSep:=EnsureRange(ColumnSep,0,Max(0,Result.Width-40));
  Result.ColumnRule:=EnsureRange(Result.ColumnRule,0,ColumnSep);
  Result.TwoColumns:=TwoColumns; Result.BodyWidth:=Result.Width;
  Result.ColumnWidth:=Max(20,(Result.BodyWidth-ColumnSep)/2);
  UpdateLengths;
  if TwoColumns then begin
    Result.Width:=Result.ColumnWidth; C.Put(lmColumnWidth,Result.Width); C.Put(lmLineWidth,Result.Width);
  end;
  Result.Lengths:=C;
end;
function DocumentTextWidth(const Preamble:string):Double;
begin Result:=DocumentMeasurements(Preamble).Width; end;
procedure DocumentPaperSize(const Preamble:string; out Width,Height:Double);
var Page:TDocumentMeasurements;
begin Page:=DocumentMeasurements(Preamble); Width:=Page.PaperWidth; Height:=Page.PaperHeight; end;
procedure DocumentPageArea(const Preamble:string; out Left,Top,Width,Height:Double);
var Page:TDocumentMeasurements;
begin
  Page:=DocumentMeasurements(Preamble);
  Left:=Page.Left; Top:=Page.Top; Width:=Page.Width; Height:=Page.Height;
end;
function DocumentPreviewWidth(const Preamble:string; Zoom:Double):Integer;
var Slides:TBeamerSettings;
begin
  Slides:=BeamerSettings(Preamble);
  if Slides.Enabled then Exit(Max(1,Round(Slides.PaperWidth*120*Zoom/72.27)+20));
  { Both previews include preview.sty's six TeX point border on each side. }
  Result:=Max(1,Round((DocumentTextWidth(Preamble)+12)*120*Zoom/72.27));
end;
end.
