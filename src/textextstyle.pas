unit TeXTextStyle;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXMacros, MathSpacing, TeXDimensions, TeXFontShapes, TeXFontData;
type
  TListFlex=record TopShrink,PartShrink,ItemStretch,ItemShrink:Byte; end;
  PTeXTextStyle=^TTeXTextStyle;
  TTeXTextStyle=record
    Encoding,Roman,Sans,Mono,DefaultFamily,Family,Series,Shape,SizeName,CJKFamily,CJKSizeScheme,CJKLineStretch:string;
    Points,BasePoints,Baseline,Spread,CJKSpacing,PendingSpread:Double;
    DefaultEncoding,PendingFamily,PendingEncoding,BoldSeries,MediumSeries:string;
    PendingPoints,PendingBaseline:Double;
    FontChanges:TFontChanges;
    SpreadPending,FrenchSpacing:Boolean;
    Lengths:TParagraphLengths;
  end;
function InitialTextStyle(const Input,Directory,Engine:string; Registry:TMacroRegistry=nil;
  ApplyDeclarations:Boolean=True):TTeXTextStyle;
procedure TextFontUnits(const Style:TTeXTextStyle; const Directory:string; out Em,Ex:Double);
function ParagraphGlue(const Space:THorizontalSpace; const Style:TTeXTextStyle; const Directory:string):TTeXGlue;
procedure ApplyParagraphLength(var Style:TTeXTextStyle; const Assignment:TLayoutLengthAssignment; const Directory:string);
procedure ApplyTextStyle(var Style:TTeXTextStyle; const Code,Directory:string);
function IsTextStyleSwitch(const Command:string):Boolean;
function TextSpaceFactor(const Word:string; Previous:Integer; French:Boolean):Integer;
procedure ReadTextStyleArguments(const Source,Command:string; var P:Integer);
function StripTextStylePrefix(const Prefix,Category:string):string;
function TextBaselineSkip(const Style:TTeXTextStyle):Double;
procedure SetTextLengths(var Context:TLengthContext; const Style:TTeXTextStyle);
function TextInterlineSpacing(const Style:TTeXTextStyle; Scale:Double):TInterlineSpacing;
function TextBaselineDistance(const Style:TTeXTextStyle; PreviousDepth,Height:Double):Double;
procedure TextCJKGlue(const Style:TTeXTextStyle; LineWidth,Indent:Double; out Stretch,Shrink:Double);
procedure ClearFontSizes;
procedure SetMathSizes(out Size:TTeXMathSize; Points:Double; const Directory:string; Registry:TMacroRegistry);
function TextScriptPoints(Points:Double; const Directory:string; Registry:TMacroRegistry=nil):Double;
function TextListFlex(const Style:TTeXTextStyle; Depth:Integer):TListFlex;
procedure TextListSpacing(const Style:TTeXTextStyle; Depth:Integer; const Directory:string; out Top,Between:Double; Item:PDouble=nil; Paragraph:PDouble=nil);
function TextListPartSkip(const Style:TTeXTextStyle; Depth:Integer; const Directory:string):Double;
procedure TextDisplaySpacing(const Style:TTeXTextStyle; ShortLine:Boolean; const Directory:string;
  out Above,Below:Double; Lengths:PLengthContext=nil);
implementation
uses Classes, SysUtils, Math, BundledTeX, TeXDocumentMetrics, TeXPackageSources, TeXFontConfig, BeamerModel;
const SizeNames:array[0..9] of string=('tiny','scriptsize','footnotesize','small','normalsize','large','Large','LARGE','huge','Huge');
var SizeTables:array[8..20] of TStringList;
    ChineseTables:array[0..1] of TStringList;
    FontSizes,ChineseSizes:TStringList;
    SizeDirectory:string;
    MathCache:array[0..63] of record Revision:QWord; Size:TTeXMathSize; end;
procedure ClearFontSizes;
var I:Integer;
begin
  FreeAndNil(FontSizes); FreeAndNil(ChineseSizes);
  for I:=Low(ChineseTables) to High(ChineseTables) do FreeAndNil(ChineseTables[I]);
  for I:=Low(SizeTables) to High(SizeTables) do FreeAndNil(SizeTables[I]);
  FillChar(MathCache,SizeOf(MathCache),0);
end;
function FontSizeValue(const Value:string):string;
begin
  Result:=Value;
  if (Value<>'') and (Value[1]='\') then Result:=FontSizes.Values[Value];
end;
procedure LoadSizes(const Directory:string);
var Source,Key,Name,A,B,C:string; P,I:Integer;
begin
  if (FontSizes<>nil) and (Directory=SizeDirectory) then Exit;
  ClearFontSizes; SizeDirectory:=Directory;
  FontSizes:=TStringList.Create; FontSizes.NameValueSeparator:=#9;
  LoadBundledText('font-sizes.tsv',FontSizes);
  Source:=ReadTeXSource(LocalTeXSource('latex.ltx',Directory));
  if Source<>'' then for I:=0 to FontSizes.Count-1 do begin
    Name:=FontSizes.Names[I]; if (Name='') or (Name[1]<>'\') then Continue;
    Key:='\def'+Name+'{'; P:=Pos(Key,Source); if P=0 then Continue;
    Inc(P,Length(Key)-1); FontSizes.ValueFromIndex[I]:=ReadTeXArgument(Source,P);
  end;
  Source:=ReadTeXSource(LocalTeXSource('fontmath.ltx',Directory)); P:=1;
  while NextTeXCommand(Source,P,Name) do if Name='DeclareMathSizes' then begin
    Key:=FontSizeValue(ReadTeXArgument(Source,P));
    A:=FontSizeValue(ReadTeXArgument(Source,P)); B:=FontSizeValue(ReadTeXArgument(Source,P));
    C:=FontSizeValue(ReadTeXArgument(Source,P));
    if Key<>'' then FontSizes.Values['math/'+Key]:=A+'/'+B+'/'+C;
  end;
end;
procedure SetMathSizes(out Size:TTeXMathSize; Points:Double; const Directory:string; Registry:TMacroRegistry);
var Value:string; P,Q,I,J,Slot:Integer; Format:TFormatSettings; Revision:QWord;
  function Amount(const S:string):Double;
  begin
    Result:=TeXDecimal(FontSizeValue(S),0);
    if (Result<=0) and (Registry<>nil) then Result:=TeXLength(S,Registry.Lengths,0,[loBarePoints]);
    if (Result<0) or (Result>=16384) then Result:=0;
  end;
  function Ratio(const Name:string; DefaultValue:Double):Double;
  var Info:TMacroInfo;
  begin
    Result:=TeXDecimal(FontSizes.Values['\'+Name],DefaultValue);
    if Registry=nil then Exit;
    Info:=Registry.Find(Name);
    if Info<>nil then Result:=EnsureRange(TeXDecimal(Info.Body,Result),0.01,10.0);
  end;
begin
  LoadSizes(Directory);
  if IsNan(Points) or (Points<=0) or (Points>=16384) then Points:=10;
  if Registry=nil then Revision:=High(QWord) else Revision:=Registry.Revision;
  Slot:=Round(Points*2) and High(MathCache);
  if (MathCache[Slot].Revision=Revision) and (MathCache[Slot].Size.Base=Points) then begin
    Size:=MathCache[Slot].Size; Exit;
  end;
  Size:=Default(TTeXMathSize); Size.Base:=Points;
  Size.ScaledExtension:=(Registry=nil) or Registry.ScaledExtension;
  if Registry<>nil then for I:=High(Registry.MathSizes) downto 0 do
    if Abs(Points-Amount(Registry.MathSizes[I,0]))<0.0001 then begin
      for J:=0 to 2 do Size.Requested[J]:=Amount(Registry.MathSizes[I,J+1]);
      Break;
    end;
  if Size.Requested[0]<=0 then begin
    Format:=DefaultFormatSettings; Format.DecimalSeparator:='.';
    Value:=FontSizes.Values['math/'+FloatToStr(Round(Points*10000)/10000,Format)];
    P:=Pos('/',Value);
    if P>0 then begin
      Q:=LastDelimiter('/',Value);
      Size.Requested[0]:=TeXDecimal(Copy(Value,1,P-1),Points);
      Size.Requested[1]:=TeXDecimal(Copy(Value,P+1,Q-P-1),0);
      Size.Requested[2]:=TeXDecimal(Copy(Value,Q+1,MaxInt),0);
    end;
  end;
  if Size.Requested[0]<=0 then Size.Requested[0]:=Points;
  if Size.Requested[1]<=0 then Size.Requested[1]:=Points*Ratio('defaultscriptratio',0.7);
  if Size.Requested[2]<=0 then Size.Requested[2]:=Points*Ratio('defaultscriptscriptratio',0.5);
  for J:=0 to 2 do Size.Design[J]:=MathDesignSize(Size.Requested[J],Directory);
  MathCache[Slot].Revision:=Revision; MathCache[Slot].Size:=Size;
end;
function TextScriptPoints(Points:Double; const Directory:string; Registry:TMacroRegistry):Double;
var Size:TTeXMathSize;
begin SetMathSizes(Size,Points,Directory,Registry); Result:=Size.Requested[1]; end;
procedure SizeTable(Base:Integer; const Directory:string);
const Standard:array[10..12,0..9] of string=(
  ('5/6','7/8','8/9.5','9/11','10/12','12/14','14.4/18','17.28/22','20.74/25','24.88/30'),
  ('6/7','8/9.5','9/11','10/12','10.95/13.6','12/14','14.4/18','17.28/22','20.74/25','24.88/30'),
  ('6/7','8/9.5','10/12','10.95/13.6','12/14.5','14.4/18','17.28/22','20.74/25','24.88/30','24.88/30'));
var Registry:TMacroRegistry; Source,Body,A,B,Name:string; I,P:Integer;
begin
  LoadSizes(Directory);
  if SizeTables[Base]<>nil then Exit;
  SizeTables[Base]:=TStringList.Create; SizeTables[Base].CaseSensitive:=True;
  if Base in [10..12] then for I:=Low(SizeNames) to High(SizeNames) do
    SizeTables[Base].Values[SizeNames[I]]:=Standard[Base,I];
  Source:=ReadTeXSource(ResolveTeXSource('size'+IntToStr(Base)+'.clo',Directory));
  if Source='' then Exit;
  Registry:=TMacroRegistry.Create;
  try
    Registry.ApplyDefinitions(Source);
    for Name in SizeNames do begin
      if Registry.Find(Name)=nil then Continue; Body:=Registry.Find(Name).Body;
      SizeTables[Base].Values['@size:'+Name]:=Body;
      if Pos('\topsep',Body)>0 then SizeTables[Base].Values['@list:'+Name]:=Body;
      P:=Pos('\@setfontsize',Body); if P=0 then Continue; Inc(P,Length('\@setfontsize'));
      ReadTeXArgument(Body,P); A:=FontSizeValue(ReadTeXArgument(Body,P)); B:=FontSizeValue(ReadTeXArgument(Body,P));
      if (TeXDecimal(A,-1)>0) and (TeXDecimal(B,-1)>0) then SizeTables[Base].Values[Name]:=A+'/'+B;
    end;
    for Name in TStringArray.Create('@listi','@listii','@listiii') do
      if Registry.Find(Name)<>nil then SizeTables[Base].Values[Name]:=Registry.Find(Name).Body;
    P:=Pos('\setlength\partopsep',Source);
    if P>0 then begin Inc(P,Length('\setlength\partopsep')); SizeTables[Base].Values['@partopsep']:=ReadTeXGroup(Source,P,'{','}'); end;
  finally Registry.Free; end;
end;
function NaturalSkip(const Body,Name:string; Level:Integer=0):Double;
  var P,A:Integer; Command:string;
  begin
    Result:=0; if Level>3 then Exit;
    P:=Pos('\'+Name,Body); if P=0 then Exit; Inc(P,Length(Name)+1); SkipTeXSpace(Body,P);
    if Copy(Body,P,1)='\' then begin
      Command:=ReadTeXCommand(Body,P);
      if Command='p@' then Result:=1
      else if Command<>'z@' then Result:=NaturalSkip(Body,Command,Level+1);
      Exit;
    end;
    A:=P; while (P<=Length(Body)) and (Body[P] in ['0'..'9','+','-','.']) do Inc(P);
    Result:=TeXDecimal(Copy(Body,A,P-A),0);
end;
function ListBody(const Style:TTeXTextStyle; Depth:Integer; const Directory:string):string;
var Base:Integer;
begin
  Base:=EnsureRange(Round(Style.BasePoints),Low(SizeTables),High(SizeTables)); SizeTable(Base,Directory);
  Result:=SizeTables[Base].Values['@listi'];
  if Depth=1 then Result:=SizeTables[Base].Values['@listii']
  else if Depth>1 then Result:=SizeTables[Base].Values['@listiii']
  else if SizeTables[Base].Values['@list:'+Style.SizeName]<>'' then Result:=SizeTables[Base].Values['@list:'+Style.SizeName];
end;
function TextListFlex(const Style:TTeXTextStyle; Depth:Integer):TListFlex;
{ Natural list lengths come from the class. The standard size files use
  these allowances in points for topsep, partopsep and itemsep + parsep. }
var Base:Integer;
begin
  Base:=EnsureRange(Round(Style.BasePoints),10,12);
  Result.PartShrink:=1+Ord((Base=12) and (Depth<2));
  Result.TopShrink:=1; Result.ItemShrink:=2; Result.ItemStretch:=2;
  if Depth>1 then begin Result.ItemStretch:=1; Result.ItemShrink:=1; end
  else if Depth=0 then begin
    if Style.SizeName='footnotesize' then begin
      Result.TopShrink:=1+Ord(Base>10); if Base=12 then Result.ItemStretch:=4;
    end else if Style.SizeName='small' then begin
      Result.TopShrink:=2+3*Ord(Base=12); if Base>10 then Result.ItemStretch:=4;
    end else begin Result.TopShrink:=Base-6; Result.ItemStretch:=4+Ord(Base=12); end;
  end;
end;
procedure TextListSpacing(const Style:TTeXTextStyle; Depth:Integer; const Directory:string; out Top,Between:Double; Item:PDouble; Paragraph:PDouble);
const SmallTop:array[10..12] of Double=(4,6,9);
      FootnoteTop:array[10..12] of Double=(3,4,6);
var Body:string; ItemSkip,ParagraphSkip:Double; Base:Integer;
begin
  Body:=ListBody(Style,Depth,Directory);
  if Body='' then begin
    Base:=EnsureRange(Round(Style.BasePoints),10,12);
    Top:=Base-2; ParagraphSkip:=Top/2; ItemSkip:=ParagraphSkip;
    if Depth>1 then begin
      if Base=12 then Top:=2.5 else Top:=2;
      ItemSkip:=Top; ParagraphSkip:=0;
    end else if Depth=1 then begin
      Top:=Top/2; if Base=12 then ParagraphSkip:=2.5 else ParagraphSkip:=2;
      ItemSkip:=ParagraphSkip;
    end else if (Style.SizeName='small') or (Style.SizeName='footnotesize') then begin
      if Style.SizeName='small' then Top:=SmallTop[Base] else Top:=FootnoteTop[Base];
      ParagraphSkip:=Max(2,Top/2); ItemSkip:=ParagraphSkip;
    end;
  end else begin Top:=NaturalSkip(Body,'topsep'); ItemSkip:=NaturalSkip(Body,'itemsep'); ParagraphSkip:=NaturalSkip(Body,'parsep'); end;
  Between:=ItemSkip+ParagraphSkip; if Item<>nil then Item^:=ItemSkip; if Paragraph<>nil then Paragraph^:=ParagraphSkip;
end;
function TextListPartSkip(const Style:TTeXTextStyle; Depth:Integer; const Directory:string):Double;
var Body:string; Base:Integer;
begin
  Body:=ListBody(Style,Depth,Directory); Base:=EnsureRange(Round(Style.BasePoints),Low(SizeTables),High(SizeTables));
  if (Body='') and (SizeTables[Base].Values['@partopsep']='') then begin
    if Depth>1 then Exit(1);
    if Base>10 then Exit(3) else Exit(2);
  end;
  if Pos('\partopsep',Body)=0 then Body:='\partopsep '+SizeTables[Base].Values['@partopsep'];
  Result:=NaturalSkip(Body,'partopsep');
end;
procedure TextDisplaySpacing(const Style:TTeXTextStyle; ShortLine:Boolean; const Directory:string;
  out Above,Below:Double; Lengths:PLengthContext);
var Body:string; Base:Integer;
  function Width(Metric:TDisplayMetric):Double;
  begin
    if (Lengths<>nil) and (Metric in Lengths^.Modified) then Exit(Lengths^.Values[Metric]/ScaledPointsPerPoint);
    if Body<>'' then Exit(NaturalSkip(Body,DisplaySkipNames[Metric]));
    Result:=ClassDisplaySkip(Base,Style.SizeName,Metric).Value/ScaledPointsPerPoint;
  end;
begin
  Base:=EnsureRange(Round(Style.BasePoints),Low(SizeTables),High(SizeTables)); SizeTable(Base,Directory);
  Body:=SizeTables[Base].Values['@size:'+Style.SizeName];
  if Pos('\abovedisplayskip',Body)=0 then Body:=SizeTables[Base].Values['@size:normalsize'];
  if ShortLine then begin
    Above:=Width(lmAboveShort); Below:=Width(lmBelowShort);
  end else begin
    Above:=Width(lmAboveDisplay); Below:=Width(lmBelowDisplay);
  end;
end;
function ChineseSize(const Name,Directory:string; Default:Double):Double; forward;
procedure ClearTextBaseline(var Style:TTeXTextStyle);
begin
  Style.Lengths.BaselineAssigned:=False;
  Style.Lengths.Width[llBaselineSkip]:=0;
end;
procedure SelectTextSpread(var Style:TTeXTextStyle);
begin
  if not Style.SpreadPending then Exit;
  if Style.Spread<>Style.PendingSpread then ClearTextBaseline(Style);
  Style.Spread:=Style.PendingSpread; Style.SpreadPending:=False;
end;
procedure NamedSize(var Style:TTeXTextStyle; const Name,Directory:string);
var Base,I,P,Q:Integer; Pair,Source,Command,Key:string;
const Chinese:array[0..1,0..9] of string=(
  ('7','-6','6','-5','5','-4','-3','-2','2','1'),
  ('-6','6','-5','5','-4','-3','-2','2','-1','1'));
const Marker='\ctex_set_font_size:Nnn';
begin
  if Style.CJKSizeScheme<>'' then begin
    LoadSizes(Directory);
    Base:=0; Pair:='ctex-c5size.clo'; if Style.CJKSizeScheme='-4' then begin Base:=1; Pair:='ctex-cs4size.clo'; end;
    if ChineseTables[Base]=nil then begin
      ChineseTables[Base]:=TStringList.Create; ChineseTables[Base].CaseSensitive:=True;
      for I:=Low(SizeNames) to High(SizeNames) do
        ChineseTables[Base].Values['\'+SizeNames[I]]:=Chinese[Base,I];
      Source:=ReadTeXSource(ResolveTeXSource(Pair,Directory)); P:=1;
      repeat
        Q:=Pos(Marker,Copy(Source,P,MaxInt)); if Q=0 then Break; Inc(P,Q-1+Length(Marker));
        Command:=ReadTeXArgument(Source,P); Key:=ReadTeXArgument(Source,P);
        if (Command<>'') and (Key<>'') then ChineseTables[Base].Values[Command]:=Trim(Key);
      until P>Length(Source);
    end;
    Key:=ChineseTables[Base].Values['\'+Name];
    if Key<>'' then begin
      Style.Points:=ChineseSize(Key,Directory,Style.Points); Style.Baseline:=1.2*Style.Points; Style.SizeName:=Name;
      SelectTextSpread(Style); ClearTextBaseline(Style); Exit;
    end;
  end;
  Base:=EnsureRange(Round(Style.BasePoints),Low(SizeTables),High(SizeTables)); SizeTable(Base,Directory);
  Pair:=SizeTables[Base].Values[Name]; P:=Pos('/',Pair);
  if P=0 then Exit;
  Style.Points:=TeXDecimal(Copy(Pair,1,P-1),Style.Points);
  Style.Baseline:=TeXDecimal(Copy(Pair,P+1,MaxInt),Style.Baseline); Style.SizeName:=Name;
  SelectTextSpread(Style); ClearTextBaseline(Style);
end;
{ TeX's space factor is a property of the horizontal list. Closing quotes
  and brackets leave it alone. A capital suppresses the first increase. }
function TextSpaceFactor(const Word:string; Previous:Integer; French:Boolean):Integer;
var I,Code:Integer;
begin
  I:=Length(Word);
  while (I>0) and (Word[I] in ['.','?','!',':',';',',',')','''',']']) do Dec(I);
  if I=0 then Result:=Previous
  else if Word[I] in ['A'..'Z'] then Result:=999 else Result:=1000;
  while I<Length(Word) do begin
    Inc(I);
    case Word[I] of
      '.','?','!':Code:=3000;
      ':':Code:=2000;
      ';':Code:=1500;
      ',':Code:=1250;
      else Continue;
    end;
    if French or (Result<1000) then Result:=1000 else Result:=Code;
  end;
end;

function IsTextStyleSwitch(const Command:string):Boolean;
begin Result:=TextStyleArity(Command)>=0; end;
procedure ReadTextStyleArguments(const Source,Command:string; var P:Integer);
var I:Integer;
begin
  for I:=1 to TextStyleArity(Command) do ReadTeXArgument(Source,P);
end;
function ChineseSize(const Name,Directory:string; Default:Double):Double;
const Fallback='8,5;7,5.5;-6,6.5;6,7.5;-5,9;5,10.5;-4,12;4,14;-3,15;3,16;-2,18;2,22;-1,24;1,26;-0,36;0,42';
var Source,Key,Value:string; P,I:Integer; Pairs:TStringList;
begin
  if ChineseSizes=nil then begin
    ChineseSizes:=TStringList.Create; Source:=ReadTeXSource(ResolveTeXSource('ctexsize.sty',Directory));
    P:=Pos('\seq_new:N \c__ctex_font_size_seq',Source);
    if P>0 then begin Delete(Source,1,P-1); P:=Pos('\clist_map_inline:nn',Source); end;
    if P>0 then begin Inc(P,Length('\clist_map_inline:nn')); Source:=ReadTeXGroup(Source,P,'{','}'); end else Source:='';
    { The size table pairs each name with its size in big points. }
    P:=1;
    while P<=Length(Source) do begin
      SkipTeXSpace(Source,P); if Copy(Source,P,1)=',' then begin Inc(P); Continue; end;
      I:=P; Key:=ReadTeXGroup(Source,P,'{','}'); Value:=ReadTeXGroup(Source,P,'{','}');
      if (Trim(Key)<>'') and (Trim(Value)<>'') then ChineseSizes.Values[Trim(Key)]:=Trim(StringReplace(Value,'bp','',[]));
      if P=I then Inc(P);
    end;
    if ChineseSizes.Count=0 then begin
      Pairs:=TStringList.Create;
      try
        Pairs.StrictDelimiter:=True; Pairs.Delimiter:=';'; Pairs.DelimitedText:=Fallback;
        for Value in Pairs do begin I:=Pos(',',Value); ChineseSizes.Values[Copy(Value,1,I-1)]:=Copy(Value,I+1,MaxInt); end;
      finally Pairs.Free; end;
    end;
  end;
  Result:=TeXDecimal(ChineseSizes.Values[Trim(Name)],Default*72/72.27)*72.27/72;
end;
function StripTextStylePrefix(const Prefix,Category:string):string;
var P,A:Integer; Command,Part:string; Remove,Changed:Boolean;
  function Matches(const Name:string):Boolean;
  var Size:string;
  begin
    Result:=False;
    if Category='@all' then Exit(IsTextStyleSwitch(Name) or (Copy(Name,1,4)='text') or (Name='emph') or (Name='underline'));
    if Category='@family' then Exit((Name='textrm') or (Name='textsf') or (Name='texttt') or
      (Name='rmfamily') or (Name='sffamily') or (Name='ttfamily') or (Name='fontfamily'));
    if Category='@series' then Exit((Name='textbf') or (Name='textmd') or (Name='bfseries') or (Name='mdseries') or (Name='fontseries') or (Name='fontseriesforce'));
    if Category='@slope' then Exit((Name='textit') or (Name='textsl') or (Name='textup') or (Name='emph') or
      (Name='itshape') or (Name='slshape') or (Name='upshape') or (Name='fontshape') or (Name='fontshapeforce'));
    if Category='\textsc' then Exit((Name='textsc') or (Name='scshape') or (Name='ulcshape') or (Name='textulc'));
    if Category='@size' then begin
      if Name='fontsize' then Exit(True); for Size in SizeNames do if Name=Size then Exit(True);
    end;
    Result:='\'+Name=Category;
  end;
begin
  Result:=Prefix; if Category='' then Exit; P:=1;
  if Copy(Prefix,1,2)<>'{\' then begin
    Command:=ReadTeXCommand(Prefix,P); if Matches(Command) then Result:=''; Exit;
  end;
  P:=2; Result:='{'; Changed:=False;
  while P<=Length(Prefix) do begin
    A:=P; Command:=ReadTeXCommand(Prefix,P); if Command='' then begin Inc(P); Continue; end;
    ReadTextStyleArguments(Prefix,Command,P);
    Part:=Copy(Prefix,A,P-A); Remove:=Matches(Command);
    Changed:=Changed or Remove;
    SkipTeXSpace(Prefix,P);
    if not Remove then Result:=Result+Part+' ';
  end;
  if not Changed then Result:=Prefix else if (Result='{') or (Result='{\selectfont ') then Result:='';
end;
procedure CTeXLineStretch(var Style:TTeXTextStyle; const Options:string);
var Value,Key:string; P:Integer;
begin
  if Style.CJKLineStretch='' then Exit;
  P:=1;
  while P<=Length(Options) do begin
    SplitTeXOption(NextTeXListItem(Options,P),Key,Value);
    if (Key='linestretch') and (Value<>'') then Style.CJKLineStretch:=Value;
  end;
end;
procedure ApplyTextStyle(var Style:TTeXTextStyle; const Code,Directory:string);
var P,Q:Integer; Command:string; Font:TDocumentFont; Assignment:TLayoutLengthAssignment;
  function Attribute:string;
  begin
    Result:=Trim(ReadTeXArgument(Code,P));
    case Result of
      '\encodingdefault':Result:=Style.DefaultEncoding;
      '\familydefault':Result:=Style.DefaultFamily;
      '\rmdefault':Result:=Style.Roman;
      '\sfdefault':Result:=Style.Sans;
      '\ttdefault':Result:=Style.Mono;
      '\seriesdefault':Result:='m';
      '\mddefault':Result:=Style.MediumSeries;
      '\bfdefault':begin Result:=Style.BoldSeries; if Result='' then Result:='b'; end;
      '\shapedefault':Result:='n';
      '\itdefault','\sldefault','\scdefault','\updefault','\ulcdefault','\swdefault','\sscdefault':
        Result:=Copy(Result,2,Length(Result)-8);
    end;
  end;
  procedure RequestAxis(const Value:string; Series,Forced:Boolean);
  var I:Integer;
  begin
    I:=Length(Style.FontChanges); SetLength(Style.FontChanges,I+1);
    Style.FontChanges[I].Value:=Value;
    Style.FontChanges[I].Series:=Series;
    Style.FontChanges[I].Forced:=Forced;
  end;
  procedure SelectFont;
  begin
    if Style.PendingEncoding<>'' then begin Style.Encoding:=Style.PendingEncoding; Style.PendingEncoding:=''; end;
    if Style.PendingFamily<>'' then begin Style.Family:=Style.PendingFamily; Style.PendingFamily:=''; end;
    if Style.FontChanges<>nil then begin
      SelectFontAxes(Style.Encoding,Style.Family,Directory,Style.Series,Style.Shape,Style.FontChanges);
      Style.FontChanges:=nil;
    end;
    if Style.PendingPoints>0 then begin
      Style.Points:=Style.PendingPoints; Style.Baseline:=Style.PendingBaseline;
      Style.PendingPoints:=0; Style.SizeName:=''; ClearTextBaseline(Style);
    end;
    SelectTextSpread(Style);
  end;
  procedure SelectAxis(const Value:string; Series:Boolean=False);
  var Change:TFontChange;
  begin
    if (Style.FontChanges<>nil) or (Style.PendingFamily<>'') or (Style.PendingEncoding<>'') then
      RequestAxis(Value,Series,False)
    else if Series and ((Value='m') or (Value='bx')) and ((Style.Series='m') or (Style.Series='bx')) then Style.Series:=Value
    else begin
      Change.Series:=Series; Change.Forced:=False; Change.Value:=Value;
      SelectFontAxes(Style.Encoding,Style.Family,Directory,Style.Series,Style.Shape,[Change]);
    end;
    SelectFont;
  end;
  procedure SelectBold;
  var Family:string;
  begin
    if Style.BoldSeries<>'' then SelectAxis(Style.BoldSeries,True)
    else begin
      Family:=Style.PendingFamily; if Family='' then Family:=Style.Family;
      if (Family=Style.Roman) or (Family=Style.Sans) or (Family=Style.Mono) then SelectAxis('bx',True)
      else SelectAxis('b',True);
    end;
  end;
  procedure RequestSize;
  var A,B:string; Em,Ex:Double; Context:TLengthContext;
  begin
    A:=ReadTeXArgument(Code,P); B:=ReadTeXArgument(Code,P);
    Context:=FontLengths(Style.Points);
    if (Pos('em',A+B)>0) or (Pos('ex',A+B)>0) then begin
      TextFontUnits(Style,Directory,Em,Ex); Context.Put(lmEm,Em); Context.Put(lmEx,Ex);
    end;
    Style.PendingPoints:=EnsureRange(TeXLength(A,Context,Style.Points,[loBarePoints]),1,240);
    Style.PendingBaseline:=Max(0,TeXLength(B,Context,Style.Baseline,[loBarePoints]));
  end;
begin
  P:=1;
  while P<=Length(Code) do begin
    if Code[P]='%' then begin P:=TeXLineEnd(Code,P); Continue; end;
    if Code[P]<>'\' then begin Inc(P); Continue; end;
    if ReadDocumentFont(Code,P,Font) then Continue;
    Q:=P; if ReadTeXDefinition(Code,Q) then begin P:=Q; Continue; end;
    Command:=ReadTeXCommand(Code,P);
    if ReadLayoutLengthAssignment(Code,Command,P,Assignment,ParagraphLengthRegisters) then begin
      ApplyParagraphLength(Style,Assignment,Directory); Continue;
    end;
    case Command of
      'rm','sf','tt','bf','it','sl','sc','textnormal','normalfont':begin
        Style.PendingEncoding:=Style.DefaultEncoding;
        Style.PendingFamily:=Style.DefaultFamily; if Style.PendingFamily='' then Style.PendingFamily:=Style.Roman;
        Style.Series:='m'; Style.Shape:='n'; Style.CJKFamily:=''; Style.FontChanges:=nil;
      end;
    end;
    case Command of
      'frenchspacing':Style.FrenchSpacing:=True;
      'nonfrenchspacing':Style.FrenchSpacing:=False;
      'textrm','rmfamily','rm':begin Style.PendingFamily:=Style.Roman; SelectFont; end;
      'textsf','sffamily','sf':begin Style.PendingFamily:=Style.Sans; SelectFont; end;
      'texttt','ttfamily','tt':begin Style.PendingFamily:=Style.Mono; SelectFont; end;
      'fontencoding':Style.PendingEncoding:=Attribute;
      'fontfamily':Style.PendingFamily:=Attribute;
      'fontseries','fontseriesforce':RequestAxis(Attribute,True,Command='fontseriesforce');
      'fontshape','fontshapeforce':RequestAxis(Attribute,False,Command='fontshapeforce');
      'fontsize':RequestSize;
      'usefont':begin
        Style.PendingEncoding:=Attribute; Style.PendingFamily:=Attribute;
        Style.Series:=Attribute; Style.Shape:=Attribute; Style.FontChanges:=nil;
        SelectFont;
      end;
      'textnormal','normalfont','selectfont':SelectFont;
      'songti':Style.CJKFamily:='zhsong'; 'heiti':Style.CJKFamily:='zhhei';
      'fangsong':Style.CJKFamily:='zhfs'; 'kaishu':Style.CJKFamily:='zhkai';
      'lishu':Style.CJKFamily:='zhli'; 'youyuan':Style.CJKFamily:='zhyou';
      'CJKfamily':Style.CJKFamily:=ReadTeXArgument(Code,P);
      'ctexset':CTeXLineStretch(Style,ReadTeXArgument(Code,P));
      'ziju':Style.CJKSpacing:=EnsureRange(TeXDecimal(ReadTeXArgument(Code,P),Style.CJKSpacing),-0.9,20);
      'zihao':begin
        Style.PendingPoints:=0; SelectFont;
        Style.Points:=ChineseSize(ReadTeXArgument(Code,P),Directory,Style.Points);
        Style.Baseline:=1.2*Style.Points; Style.SizeName:='';
        SelectTextSpread(Style); ClearTextBaseline(Style);
      end;
      'textbf','bfseries','bf':SelectBold;
      'textmd','mdseries':if Style.MediumSeries='' then SelectAxis('m',True) else SelectAxis(Style.MediumSeries,True);
      'textit','itshape','it':SelectAxis('it');
      'textsl','slshape','sl':SelectAxis('sl');
      'textsc','scshape','sc':SelectAxis('sc');
      'textup','upshape':SelectAxis('up');
      'textulc','ulcshape':SelectAxis('ulc');
      'textsw','swshape':SelectAxis('sw');
      'textssc','sscshape':SelectAxis('ssc');
      'emph':if (Pos('it',Style.Shape)>0) or (Pos('sl',Style.Shape)>0) then SelectAxis('up') else SelectAxis('it');
      'linespread','baselinestretch':begin
        Style.PendingSpread:=Max(0,TeXDecimal(ReadTeXArgument(Code,P),Style.Spread)); Style.SpreadPending:=True;
      end;
      'setlength','addtolength':begin ReadTeXArgument(Code,P); ReadTeXArgument(Code,P); end;
      else if IsTextStyleSwitch(Command) then begin
        Style.PendingPoints:=0; SelectFont; NamedSize(Style,Command,Directory);
      end;
    end;
    { Prefixes contain arguments such as color names. They must not execute
      formatting commands hidden inside those arguments. }
    if (Command='textcolor') or (Command='color') then begin
      SkipTeXSpace(Code,P); if Copy(Code,P,1)='[' then ReadTeXGroup(Code,P,'[',']'); ReadTeXArgument(Code,P);
    end;
  end;
end;
procedure TextFontUnits(const Style:TTeXTextStyle; const Directory:string; out Em,Ex:Double);
var Points:Double; Font:TTeXFontMetric;
begin
  Em:=Style.Points; Ex:=Em*0.430556;
  if Style.Encoding='TU' then begin Ex:=Em*0.431; Exit; end;
  Points:=Style.Points;
  Font:=TeXFontMetric(MetricFontShape(Style.Family,Style.Series,Style.Shape,Points,Directory,Style.Encoding,@Points));
  if (Font<>nil) and (Length(Font.Parameters)>4) then Ex:=Points*Font.Parameters[4];
  if (Font<>nil) and (Length(Font.Parameters)>5) then Em:=Points*Font.Parameters[5];
end;
function ParagraphGlue(const Space:THorizontalSpace; const Style:TTeXTextStyle; const Directory:string):TTeXGlue;
var Em,Ex:Double;
  function Relative(const Dimension:TSpaceDimension):Boolean;
  begin Result:=(Dimension.Units='em') or (Dimension.Units='ex'); end;
begin
  if Relative(Space.Width) or Relative(Space.Stretch) or Relative(Space.Shrink) then
    TextFontUnits(Style,Directory,Em,Ex)
  else begin Em:=Style.Points; Ex:=Em*0.430556; end;
  Result:=GlueInPoints(Space,Em,Ex);
end;
procedure ApplyParagraphLength(var Style:TTeXTextStyle; const Assignment:TLayoutLengthAssignment; const Directory:string);
var Width:Double; Glue:TTeXGlue;
begin
  if Assignment.Space.Width.Units='ccwd' then
    Width:=Assignment.Space.Width.Value*Style.Points*(1+Style.CJKSpacing)
  else begin Glue:=ParagraphGlue(Assignment.Space,Style,Directory); Width:=Glue.Width; end;
  if Assignment.Add then
    if Assignment.Target=llBaselineSkip then Width:=Width+TextBaselineSkip(Style)
    else Width:=Width+Style.Lengths.Width[Assignment.Target];
  Style.Lengths.Width[Assignment.Target]:=EnsureRange(Width,-16384,16384);
  if Assignment.Target=llBaselineSkip then Style.Lengths.BaselineAssigned:=True;
  if Assignment.Target=llParIndent then Style.Lengths.IndentAssigned:=True;
end;
function InitialTextStyle(const Input,Directory,Engine:string; Registry:TMacroRegistry; ApplyDeclarations:Boolean):TTeXTextStyle;
var P,Q,A:Integer; Preamble,Command,Options,Packages,Value,Header,Declarations,DocumentDefinitions:string; Info:TMacroInfo; UserDefinitions:TMacroRegistry; Font:TDocumentFont; SizeExplicit:Boolean; Slides:TBeamerSettings;
    Assignment:TLayoutLengthAssignment;
  procedure Family(const Name:string; var Value:string);
  var I:Integer; S:string;
  begin
    if Registry=nil then Exit; Info:=Registry.Find(Name); if Info=nil then Exit;
    S:=Trim(Info.Body); if S='' then Exit;
    for I:=1 to Length(S) do if not (S[I] in ['a'..'z','A'..'Z','0'..'9']) then Exit;
    Value:=S;
  end;
  procedure CTeXSpacing(const Options:string);
  const Marker='\l__ctex_line_spread_fp {';
  var Source,Part,Compact:string; Parts:TStringList; P:Integer;
  begin
    Compact:=StringReplace(Options,' ','',[rfReplaceAll]);
    Result.CJKLineStretch:='1'; CTeXLineStretch(Result,Options);
    if CTeXChineseScheme(Options) then begin
      { ctex-scheme-chinese.def chooses c5size unless a class/package size
        was supplied. This affects Latin text as well as Chinese glyphs. }
      if not Slides.Enabled then begin
        if not SizeExplicit then Result.CJKSizeScheme:='5';
        Source:=ReadTeXSource(ResolveTeXSource('ctex-scheme-chinese.def',Directory));
        P:=Pos(Marker,Source);
        if P>0 then begin Inc(P,Length(Marker)-1); Result.Spread:=TeXDecimal(ReadTeXGroup(Source,P,'{','}'),1.3); end
        else Result.Spread:=1.3;
      end;
    end;
    Parts:=TStringList.Create;
    try
      Parts.StrictDelimiter:=True; Parts.Delimiter:=','; Parts.DelimitedText:=Compact;
      for Part in Parts do begin
        if Copy(Part,1,11)='linespread=' then Result.Spread:=TeXDecimal(Copy(Part,12,MaxInt),Result.Spread);
        if (Part='zihao=5') or (Part='c5size') then Result.CJKSizeScheme:='5';
        if (Part='zihao=-4') or (Part='cs4size') then Result.CJKSizeScheme:='-4';
        if (Part='zihao=false') or (Part='10pt') or (Part='11pt') or (Part='12pt') then Result.CJKSizeScheme:='';
      end;
    finally Parts.Free; end;
  end;
begin
  Preamble:=ActiveTeXSource(Input,Engine); Slides:=BeamerSettings(Preamble);
  Result:=Default(TTeXTextStyle); Result.BasePoints:=DocumentFontPoints(Preamble);
  Result.Points:=Result.BasePoints; Result.Baseline:=Result.Points*1.2;
  Result.Spread:=1; Result.Lengths:=DefaultParagraphLengths; Result.Encoding:='OT1';
  Result.Roman:='cmr'; Result.Sans:='cmss'; Result.Mono:='cmtt';
  { fonttext.ltx chooses TU and Latin Modern whenever Unicode math codes
    are available, including XeLaTeX/LuaLaTeX without fontspec. }
  if (Engine='xelatex') or (Engine='lualatex') then begin
    Result.Encoding:='TU'; Result.Roman:='lmr'; Result.Sans:='lmss'; Result.Mono:='lmtt';
  end;
  Family('rmdefault',Result.Roman); Family('sfdefault',Result.Sans); Family('ttdefault',Result.Mono);
  Header:=TeXStylePreamble(Preamble); Declarations:=''; DocumentDefinitions:=''; P:=1; SizeExplicit:=False;
  while P<=Length(Header) do begin
    if Header[P]='%' then begin P:=TeXLineEnd(Header,P); Continue; end;
    if Header[P]<>'\' then begin Inc(P); Continue; end;
    if ReadDocumentFont(Header,P,Font) then Continue;
    Q:=P; if ReadTeXDefinition(Header,Q) then begin DocumentDefinitions:=DocumentDefinitions+Copy(Header,P,Q-P); P:=Q; Continue; end;
    A:=P; Command:=ReadTeXCommand(Header,P);
    if ApplyDeclarations and ReadLayoutLengthAssignment(Header,Command,P,Assignment,ParagraphLengthRegisters,Engine,RegistryLengths(Registry)) then begin
      Declarations:=Declarations+Copy(Header,A,P-A)+'\relax '; Continue;
    end;
    if IsTextStyleSwitch(Command) or (Command='ctexset') then begin
      if Command='ctexset' then ReadTeXArgument(Header,P)
      else ReadTextStyleArguments(Header,Command,P);
      if ApplyDeclarations then Declarations:=Declarations+Copy(Header,A,P-A);
      Continue;
    end;
    if Command='documentclass' then begin
      ReadPackageDeclaration(Header,P,Options,Value);
      SizeExplicit:=TeXListContains(Options,'10pt') or TeXListContains(Options,'11pt') or TeXListContains(Options,'12pt');
      if Pos('ctex',Value)=1 then CTeXSpacing(Options);
      Continue;
    end;
    if not IsPackageCommand(Command) then begin
      Q:=P; SkipTeXSpace(Header,Q);
      while (Copy(Header,Q,1)='{') or (Copy(Header,Q,1)='[') do begin
        if Header[Q]='{' then ReadTeXGroup(Header,Q,'{','}') else ReadTeXGroup(Header,Q,'[',']');
        SkipTeXSpace(Header,Q); P:=Q;
      end;
      Continue;
    end;
    ReadPackageDeclaration(Header,P,Options,Packages);
    if TeXListContains(Packages,'ctex') then CTeXSpacing(Options);
    if TeXListContains(Packages,'fontenc') then begin
      Q:=LastDelimiter(',',Options); Value:=Trim(Copy(Options,Q+1,MaxInt));
      if (Value='OT1') or (Value='T1') then Result.Encoding:=Value;
    end;
    if TeXListContains(Packages,'lmodern') then begin
      Result.Roman:='lmr'; Result.Sans:='lmss'; Result.Mono:='lmtt';
      if TeXListContains(Options,'variablett') then Result.Mono:='lmvtt';
    end;
  end;
  Value:=''; Result.MediumSeries:='m'; UserDefinitions:=TMacroRegistry.Create;
  try
    UserDefinitions.ApplyDefinitions(DocumentDefinitions);
    if UserDefinitions.Find('rmdefault')<>nil then Result.Roman:=Trim(UserDefinitions.Find('rmdefault').Body);
    if UserDefinitions.Find('sfdefault')<>nil then Result.Sans:=Trim(UserDefinitions.Find('sfdefault').Body);
    if UserDefinitions.Find('ttdefault')<>nil then Result.Mono:=Trim(UserDefinitions.Find('ttdefault').Body);
    if UserDefinitions.Find('bfdefault')<>nil then Result.BoldSeries:=Trim(UserDefinitions.Find('bfdefault').Body);
    if UserDefinitions.Find('mddefault')<>nil then Result.MediumSeries:=Trim(UserDefinitions.Find('mddefault').Body);
    if UserDefinitions.Find('familydefault')<>nil then Value:=Trim(UserDefinitions.Find('familydefault').Body);
  finally UserDefinitions.Free; end;
  Result.Family:=Result.Roman; Result.Series:='m'; Result.Shape:='n'; NamedSize(Result,'normalsize',Directory);
  if ApplyDeclarations and (Pos('\parindent',Header)>0) then
    Result.Lengths.Width[llParIndent]:=DocumentClassParagraphIndent(Header,Result.Points,Engine);
  if Slides.Enabled and not Slides.Serif then Result.Family:=Result.Sans;
  if Value='\rmdefault' then Result.Family:=Result.Roman
  else if Value='\sfdefault' then Result.Family:=Result.Sans
  else if Value='\ttdefault' then Result.Family:=Result.Mono
  else if (Value<>'') and (Pos('\',Value)=0) then Result.Family:=Value;
  Result.DefaultFamily:=Result.Family; Result.DefaultEncoding:=Result.Encoding;
  { CTeX sets the font in bp, while list and display glue follow the class. }
  if Result.CJKSizeScheme='5' then Result.BasePoints:=10
  else if Result.CJKSizeScheme='-4' then Result.BasePoints:=12;
  if Registry<>nil then begin Info:=Registry.Find('baselinestretch'); if Info<>nil then Result.Spread:=Max(0,TeXDecimal(Info.Body,Result.Spread)); end;
  { Run only declarations at top level, leaving macro definitions opaque. }
  if ApplyDeclarations then begin
    ApplyTextStyle(Result,Declarations,Directory);
    { The LaTeX kernel calls \normalsize when entering the document. }
    if (Result.SpreadPending or Result.Lengths.BaselineAssigned) and (TeXHeaderLength(Header)>0) then begin
      SelectTextSpread(Result); ClearTextBaseline(Result);
    end;
  end;
end;
procedure TextCJKGlue(const Style:TTeXTextStyle; LineWidth,Indent:Double; out Stretch,Shrink:Double);
var Em,Reserve,Remainder:Double; N:Integer; Value:string;
begin
  Stretch:=0.08*TextBaselineSkip(Style); Shrink:=Abs(Style.CJKSpacing*Style.Points);
  if Style.CJKLineStretch='' then Exit;
  Em:=Style.Points*(1+Style.CJKSpacing); if Em<=0 then begin Stretch:=0; Exit; end;
  { ctex.sty, ctex_update_stretch / ctex_update_ziju: reserve one
    character by default, distributing the remaining line width as glue. }
  if Style.CJKSpacing<>0 then begin
    Remainder:=LineWidth-Style.Points; N:=Trunc(Remainder/Em); Remainder:=Remainder-N*Em;
    if (Indent<>0) and (N>=3) then Dec(N,2);
    if N>0 then begin Stretch:=Remainder/N; Shrink:=Min(Shrink,Max(0,(Em-Remainder)/(N+1))); end
    else Stretch:=0;
    Exit;
  end;
  Value:=Style.CJKLineStretch; if Value='\maxdimen' then Exit;
  Value:=StringReplace(Value,'\ccwd','em',[rfReplaceAll]);
  if Value='em' then Value:='1em';
  Val(Value,Reserve,N);
  if N=0 then begin
    if IsNan(Reserve) or IsInfinite(Reserve) or (Reserve<0) then Exit;
    if Reserve>=Max(0,(LineWidth-Em)/Em) then begin Stretch:=0; Exit; end;
    Reserve:=Reserve*Em;
  end else Reserve:=TeXLength(Value,FontLengths(Em),-1,[loClamp]);
  if IsNan(Reserve) or IsInfinite(Reserve) or (Reserve<0) then Exit;
  if Reserve>=LineWidth-Em then begin Stretch:=0; Exit; end;
  N:=Trunc((LineWidth-Em-Reserve)/Em);
  if N>0 then Stretch:=Max(0,(LineWidth-Em-N*Em)/N) else Stretch:=0;
end;
function TextBaselineSkip(const Style:TTeXTextStyle):Double;
begin
  if Style.Lengths.BaselineAssigned then Exit(Style.Lengths.Width[llBaselineSkip]);
  Result:=Style.Baseline*Style.Spread;
end;
procedure SetTextLengths(var Context:TLengthContext; const Style:TTeXTextStyle);
var Metric:TLengthMetric;
begin
  if Style.Baseline>0 then Context.Put(lmBaseline,TextBaselineSkip(Style));
  for Metric:=lmLineSkip to lmParIndent do Context.Put(Metric,Style.Lengths.Width[LayoutTargets[Metric]]);
end;
function TextInterlineSpacing(const Style:TTeXTextStyle; Scale:Double):TInterlineSpacing;
begin
  Result.Baseline:=TextBaselineSkip(Style)*Scale;
  Result.LineSkip:=Style.Lengths.Width[llLineSkip]*Scale;
  Result.Limit:=Style.Lengths.Width[llLineSkipLimit]*Scale;
end;
function TextBaselineDistance(const Style:TTeXTextStyle; PreviousDepth,Height:Double):Double;
begin
  Result:=PreviousDepth+Height+InterlineGlue(TextInterlineSpacing(Style,1),PreviousDepth,Height);
end;
finalization
  ClearFontSizes;
end.
