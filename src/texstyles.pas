unit TeXStyles;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, TeXMacros, TeXSectioning, MathSpacing, TeXTextStyle, TeXDimensions;
type
  TTheoremSpacing=(thmList,thmPackage,thmClass);
  THeadingFormat=record
    Shape,Format,LabelCode,Separator,BeforeCode,AfterCode:string;
    NameBefore,NameAfter,NumberCode:string;
    Left,Right,Above,Below:string;
    Custom,Numberless,IndentAfter:Boolean;
  end;
  THeadingStyle=record
    Points:Double;
    Bold,Italic,HasColor,HasAlignment:Boolean;
    Family:string;
    Alignment:TParagraphAlignment;
    Color:Integer;
  end;
  TStyleRegistry=class
    Registry:TMacroRegistry;
    References:Integer;
    constructor Create(Value:TMacroRegistry);
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;
  TTeXStyles=class
  private
    FHeadings,FStarred:array[0..6] of THeadingFormat;
    FNumberFormats:array[0..6] of TSectionFormat;
    FNumberRevision:QWord;
    FNames,FVisited:TStringList;
    FRegistry:TMacroRegistry;
    FRegistryOwner:TStyleRegistry;
    FDirectory:string;
    FReadBytes:Integer;
    FBaseText:TTeXTextStyle;
    FNumberDepth:Integer;
    FHasChapters,FIndentFirst:Boolean;
    FTheoremSpacing:TTheoremSpacing;
    FExpansionBudget,FTextDepth:Integer;
    procedure ReleaseRegistry;
    procedure OwnRegistry;
    procedure PrepareNumberFormats;
    function Expand(const Code,Counter,Number:string; Depth:Integer):string;
    procedure Scan(const Source,Directory:string; Imports:Boolean; Depth:Integer=0);
    procedure Keys(const Source,Heading:string; Depth:Integer=0);
    procedure CTeXDefaults(const Options,DocumentClass,Directory:string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Load(const Input,Directory:string; Registry:TMacroRegistry=nil);
    procedure Assign(Other:TTeXStyles; CopyImports:Boolean=False);
    procedure Apply(const Source:string; Imports:Boolean=False; State:PSectionState=nil);
    function CounterRegistry:TMacroRegistry;
    function BoxPoints(Metric:TBoxMetric; Local:TMacroRegistry):Double;
    function ArrayStretch(Local:TMacroRegistry):Double;
    function Heading(const Name:string; Starred:Boolean):THeadingFormat;
    function HeadingNumber(const State:TSectionState; const Name:string):string;
    function HeadingLabel(const Code:string; const State:TSectionState; Registry:TMacroRegistry=nil):string;
    function Style(const Code:string; TextStyle:PTeXTextStyle=nil):THeadingStyle;
    function StandardDefinition(const Name:string):Boolean;
    function Text(const Code,Counter,Number:string):string;
    function Caption(const Kind,Number:string):string;
    function Name(const Command,Default:string):string;
    function BibliographyTitle:string;
    property HasChapters:Boolean read FHasChapters;
    property TheoremSpacing:TTheoremSpacing read FTheoremSpacing;
    property NumberDepth:Integer read FNumberDepth;
  end;
function TeXStyleDimension(const Value:string; Em:Double):Double;
implementation
uses Math, Contnrs, TeXPackageSources, TeXDocumentMetrics;
type TStyleCache=class
  Key:string;
  Styles:TTeXStyles;
  destructor Destroy; override;
end;
var StyleCache:TObjectList;
function TeXStyleDimension(const Value:string; Em:Double):Double;
var S:string; P:Integer; Amount:TTeXQuantity;
begin
  Result:=0; S:=Trim(Value); if S='\z@' then Exit;
  if S='\quad' then Exit(Em); if S='\qquad' then Exit(2*Em);
  if (S='\enspace') or (S='\enskip') then Exit(Em/2);
  if S='\,' then Exit(Em/6); if S='\:' then Exit(Em*2/9); if S='\;' then Exit(Em*5/18);
  if Pos('\hspace',S)=1 then begin P:=1; ReadTeXCommand(S,P); S:=ReadTeXGroup(S,P,'{','}'); end;
  P:=1;
  if ReadTeXQuantity(S,P,FontLengths(Em),qDimension,Amount) then Result:=Amount.Value/ScaledPointsPerPoint;
end;
function ReadStartSection(const Code:string; Points:Double; var H:THeadingFormat):Boolean;
var P:Integer;
begin
  P:=Pos('\@startsection',Code); Result:=P>0; if not Result then Exit;
  Inc(P,Length('\@startsection')); ReadTeXGroup(Code,P,'{','}'); ReadTeXGroup(Code,P,'{','}');
  H.Left:=ReadTeXGroup(Code,P,'{','}'); H.Above:=ReadTeXGroup(Code,P,'{','}');
  H.Below:=ReadTeXGroup(Code,P,'{','}'); H.Format:=ReadTeXGroup(Code,P,'{','}');
  H.IndentAfter:=TeXStyleDimension(H.Above,Points)>=0;
  { latex.ltx's @xsect uses a nonpositive afterskip for a run-in heading. }
  H.Shape:='hang'; if TeXStyleDimension(H.Below,Points)<=0 then H.Shape:='runin';
end;
constructor TTeXStyles.Create;
begin
  inherited Create; FNames:=TStringList.Create; FNames.CaseSensitive:=True;
  FVisited:=TStringList.Create; FVisited.CaseSensitive:=True;
end;
destructor TTeXStyles.Destroy;
begin ReleaseRegistry; FVisited.Free; FNames.Free; inherited Destroy; end;
constructor TStyleRegistry.Create(Value:TMacroRegistry);
begin inherited Create; Registry:=Value; References:=1; end;
destructor TStyleRegistry.Destroy;
begin Registry.Free; inherited Destroy; end;
procedure TStyleRegistry.Retain;
begin Inc(References); end;
procedure TStyleRegistry.Release;
begin Dec(References); if References=0 then Free; end;
procedure TTeXStyles.ReleaseRegistry;
begin
  if FRegistryOwner<>nil then FRegistryOwner.Release;
  FRegistryOwner:=nil; FRegistry:=nil;
end;
procedure TTeXStyles.OwnRegistry;
var Value:TMacroRegistry;
begin
  if (FRegistryOwner=nil) or (FRegistryOwner.References=1) then Exit;
  Value:=FRegistry.Clone; ReleaseRegistry;
  FRegistry:=Value; FRegistryOwner:=TStyleRegistry.Create(Value);
end;
destructor TStyleCache.Destroy;
begin Styles.Free; inherited Destroy; end;
procedure TTeXStyles.Keys(const Source,Heading:string; Depth:Integer);
var Key,Value,Target:string; P,Q,I:Integer; H:THeadingFormat;
begin
  if Depth>16 then Exit;
  P:=1;
  while P<=Length(Source) do begin
    if not SplitTeXOption(NextTeXListItem(Source,P),Key,Value) then Continue;
    Key:=StringReplace(Key,' ','',[rfReplaceAll]); Target:=Heading; Q:=Pos('/',Key);
    if Q>0 then begin Target:=Copy(Key,1,Q-1); Key:=Copy(Key,Q+1,MaxInt); end;
    I:=SectionIndex(Target);
    if I<0 then begin
      if SectionIndex(Key)>=0 then Keys(Value,Key,Depth+1)
      else if (Length(Key)>4) and (Copy(Key,Length(Key)-3,4)='name') then FNames.Values[Key]:=Value;
      Continue;
    end;
    if (Key=Target) or (Key='') then begin Keys(Value,Target,Depth+1); Continue; end;
    H:=FHeadings[I]; H.Custom:=True;
    case Key of
      'format':H.Format:=Value;
      'name':begin
        Q:=1; H.NameBefore:=NextTeXListItem(Value,Q); H.NameAfter:=NextTeXListItem(Value,Q);
        H.LabelCode:=H.NameBefore+H.NumberCode+H.NameAfter;
      end;
      'number':begin H.NumberCode:=Value; H.LabelCode:=H.NameBefore+Value+H.NameAfter; end;
      'aftername':H.Separator:=Value;
      'beforeskip':H.Above:=Value;
      'afterskip':H.Below:=Value;
      'afterindent':H.IndentAfter:=Value<>'false';
      'indent':H.Left:=Value;
      'titleformat':H.BeforeCode:=Value;
      'runin':if Value='true' then H.Shape:='runin' else if Value='false' then H.Shape:='hang';
      'hang':if Value='false' then H.Shape:='block';
      else Continue;
    end;
    FHeadings[I]:=H; FStarred[I]:=H;
  end;
end;
procedure TTeXStyles.CTeXDefaults(const Options,DocumentClass,Directory:string);
var Source,Scheme,Base,Target:string; P:Integer; HeadingEnabled:Boolean;
begin
  HeadingEnabled:=CTeXHeadings(Options,Pos('ctex',DocumentClass)=1);
  Scheme:='plain'; if CTeXChineseScheme(Options) then Scheme:='chinese';
  if Scheme='chinese' then begin
    if not HeadingEnabled and (DocumentClass<>'ctexbeamer') then FIndentFirst:=True;
    Source:=ReadTeXSource(ResolveTeXSource('ctex-name-utf8.cfg',Directory));
    P:=Pos('{ ctex }',Source);
    if P>0 then begin Inc(P,Length('{ ctex }')); Keys(ReadTeXGroup(Source,P,'{','}'),''); end
    else Keys('contentsname=目录,listfigurename=插图,listtablename=表格,figurename=图,tablename=表,'+
      'abstractname=摘要,indexname=索引,bibname=参考文献,appendixname=附录,proofname=证明,'+
      'algorithmname=算法,refname=参考文献,part/name={第,部分},chapter/name={第,章}','');
  end;
  { The package only changes headings when heading is enabled; ctex classes
    enable them. Its .def files express their styles as ctex_set:nn keys. }
  if not HeadingEnabled then Exit;
  Base:=DocumentClass; if Pos('ctex',Base)=1 then Delete(Base,1,4);
  if Base='art' then Base:='article'; if Base='rep' then Base:='report';
  Source:=ReadTeXSource(ResolveTeXSource('ctex-scheme-'+Scheme+'-'+Base+'.def',Directory));
  if (Source='') and (Scheme='chinese') and (Base<>'beamer') then begin
    for P:=0 to High(FHeadings) do Keys('aftername=\quad,afterindent=true',SectionNames[P]);
    Keys('section/format=\Large\bfseries\centering,part/number=\chinese{part},part/hang=false','');
    if Base='article' then Keys('format=\Large\bfseries\centering,beforeskip=4ex,afterskip=3ex','part')
    else begin
      Keys('format=\huge\bfseries\centering,aftername=\par\vskip20pt','part');
      Keys('format=\huge\bfseries\centering,number=\chinese{chapter},hang=false,beforeskip=50pt,afterskip=40pt','chapter');
    end;
  end;
  P:=1;
  while P<=Length(Source) do begin
    if Copy(Source,P,12)='\ctex_set:nn' then begin
      Inc(P,12); Target:=ReadTeXGroup(Source,P,'{','}'); Keys(ReadTeXGroup(Source,P,'{','}'),Trim(Target));
    end else Inc(P);
  end;
end;
procedure TTeXStyles.Scan(const Source,Directory:string; Imports:Boolean; Depth:Integer);
var P,Q,I,Number:Integer; Cmd,Target,Value,Option,Shape,Path,Imported,Base,NumberBody:string;
    Star,Numberless:Boolean; H:THeadingFormat; M:TMacroInfo; Items:Integer;
    Assignment:TTeXRegisterAssignment; Metric:TLengthMetric;
begin
  if Depth>12 then Exit; P:=1;
  while P<=Length(Source) do begin
    if Source[P]='%' then begin P:=TeXLineEnd(Source,P); Continue; end;
    if Source[P]<>'\' then begin Inc(P); Continue; end;
    Q:=P;
    if ReadTeXDefinition(Source,Q) then begin
      Value:=Copy(Source,P,Q-P); Target:=TeXDefinitionName(Value);
      I:=SectionIndex(Target);
      if I>=0 then begin
        H:=FHeadings[I];
        if ReadStartSection(Value,FBaseText.Points,H) then begin FHeadings[I]:=H; FStarred[I]:=H; end;
      end;
      if ((Target='@part') or (Target='part')) and (Pos('\partname',Value)>0) then begin
        H:=FHeadings[0]; H.LabelCode:='\partname~\thepart'; H.NumberCode:='\thepart';
        H.NameBefore:='\partname~'; H.Shape:='display'; FHeadings[0]:=H; FStarred[0]:=H;
      end;
      if (Copy(Target,Length(Target)-3,4)='name') or (Pos('fnum@',Target)=1) then begin
        OwnRegistry;
        FRegistry.ApplyDefinitions(Value); M:=FRegistry.Find(Target); if M<>nil then FNames.Values[Target]:=M.Body;
      end;
      if (Target='arraystretch') or ((Copy(Target,1,3)='the') and (SectionIndex(Copy(Target,4,MaxInt))>=0)) then begin
        OwnRegistry; FRegistry.ApplyDefinitions(Value);
      end;
      P:=Q; Continue;
    end;
    if SkipTeXLiteral(Source,P) then Continue;
    Cmd:=ReadTeXCommand(Source,P);
    { A supplied registry can precede the local style declarations. }
    if Imports and (Depth=0) and (Cmd='setlength') and
       ReadTeXRegisterAssignment(Source,Q,Assignment,FRegistry) and BoxMetric(Assignment.Name,Metric) then begin
      if not (Metric in RegistryLengths(FRegistry)^.Modified) then begin
        OwnRegistry; FRegistry.ApplyRegister(Assignment);
      end;
      P:=Q; Continue;
    end;
    if (Cmd='setcounter') or (Cmd='addtocounter') then begin
      Target:=ReadTeXGroup(Source,P,'{','}'); Value:=ReadTeXGroup(Source,P,'{','}');
      if (Target='secnumdepth') and TryStrToInt(Trim(Value),Number) then
        if Cmd='setcounter' then FNumberDepth:=Number
        else FNumberDepth:=EnsureRange(Int64(FNumberDepth)+Number,Low(Integer),High(Integer));
      Continue;
    end;
    if Cmd='appendix' then begin
      { Class and package sources can mention \appendix in a hook or alias.
        Only a document declaration changes the current counter format. }
      if Depth>0 then Continue;
      Target:='section'; if FHasChapters then Target:='chapter';
      OwnRegistry; FRegistry.ApplyDefinitions('\renewcommand{\the'+Target+'}{\Alph{'+Target+'}}'); Continue;
    end;
    if Cmd='begin' then begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if (Cmd='ctexset') then begin Keys(ReadTeXGroup(Source,P,'{','}'),''); Continue; end;
    if (Cmd='titleformat') or (Cmd='titlespacing') then begin
      Star:=Copy(Source,P,1)='*'; if Star then Inc(P);
      Target:=ReadTeXGroup(Source,P,'{','}'); Numberless:=Pos('numberless',Target)>0;
      Q:=1; while (Q<=Length(Target)) and (Target[Q]<>'\') do Inc(Q);
      Target:=ReadTeXCommand(Target,Q); I:=SectionIndex(Target); if I<0 then Continue;
      if Numberless then H:=FStarred[I] else H:=FHeadings[I]; H.Custom:=True;
      if Cmd='titlespacing' then begin
        H.Left:=ReadTeXGroup(Source,P,'{','}'); H.Above:=ReadTeXGroup(Source,P,'{','}');
        H.Below:=ReadTeXGroup(Source,P,'{','}'); H.Right:=ReadTeXGroup(Source,P,'[',']');
        H.IndentAfter:=not Star;
      end else if Star then H.Format:=ReadTeXGroup(Source,P,'{','}')
      else begin
        Shape:=ReadTeXGroup(Source,P,'[',']'); if Shape='' then Shape:='hang'; H.Shape:=Shape;
        H.Format:=ReadTeXGroup(Source,P,'{','}'); H.LabelCode:=ReadTeXGroup(Source,P,'{','}');
        H.NameBefore:=''; H.NameAfter:=''; H.NumberCode:=H.LabelCode;
        H.Separator:=ReadTeXGroup(Source,P,'{','}'); H.BeforeCode:=ReadTeXGroup(Source,P,'{','}'); H.AfterCode:=ReadTeXGroup(Source,P,'[',']');
      end;
      if Numberless then begin H.Numberless:=True; FStarred[I]:=H; end
      else begin FHeadings[I]:=H; if not FStarred[I].Numberless then FStarred[I]:=H; end;
      Continue;
    end;
    if not Imports then Continue;
    if not ((Cmd='documentclass') or (Cmd='LoadClass') or IsPackageCommand(Cmd) or (Cmd='input') or (Cmd='include')) then Continue;
    ReadPackageDeclaration(Source,P,Option,Value);
    if (Value='') and (Cmd='input') then begin Q:=P; while (P<=Length(Source)) and not (Source[P] in [' ',#10,#13,'\','{','}']) do Inc(P); Value:=Copy(Source,Q,P-Q); end;
    Items:=1;
    while Items<=Length(Value) do begin
      Base:=NextTeXListItem(Value,Items);
      if Base='indentfirst' then FIndentFirst:=True;
      if IsPackageCommand(Cmd) and (Base='amsthm') and (FTheoremSpacing=thmList) then FTheoremSpacing:=thmPackage;
      if (Cmd='documentclass') or (Cmd='LoadClass') then
        case Base of
          'amsart','amsbook','amsproc':FTheoremSpacing:=thmClass;
          'book','report','ctexbook','ctexrep':FHasChapters:=True;
        end;
      Path:=Trim(Base); if (Path='') or (Pos('\',Path)>0) then Continue;
      if ExtractFileExt(Path)='' then
        if (Cmd='documentclass') or (Cmd='LoadClass') then Path:=Path+'.cls'
        else if IsPackageCommand(Cmd) then Path:=Path+'.sty' else Path:=Path+'.tex';
      Path:=ResolveTeXSource(Path,Directory);
      if (Path<>'') and (FVisited.IndexOf(Path)<0) and (FVisited.Count<64) then begin
        FVisited.Add(Path); Imported:=ReadTeXSource(Path);
        if FReadBytes+Length(Imported)<=2*1024*1024 then begin
          Inc(FReadBytes,Length(Imported));
          { Package definitions may contain inactive language branches.
            Class names come from the registry; execute only the selected
            hyperref language definition, not every branch in its source. }
          if Base='hyperref' then begin
            { Private package macros are deliberately omitted by the macro
              registry. Read the selected language block from its source. }
            Q:=Pos('\def\HyLang@english',Imported);
            if Q>0 then begin
              ReadTeXCommand(Imported,Q); ReadTeXCommand(Imported,Q);
              Scan(ReadTeXGroup(Imported,Q,'{','}'),ExtractFileDir(Path),False,Depth+1);
            end;
          end else Scan(Imported,ExtractFileDir(Path),True,Depth+1);
        end;
      end;
      if (Base='ctex') or (Base='ctexart') or (Base='ctexbook') or (Base='ctexrep') or (Base='ctexbeamer') then begin
        if Base='ctex' then NumberBody:='article' else NumberBody:=Base;
        CTeXDefaults(Option,NumberBody,Directory);
      end;
    end;
  end;
end;
procedure TTeXStyles.Load(const Input,Directory:string; Registry:TMacroRegistry);
var I:Integer; M:TMacroInfo; H:THeadingFormat; Names:TStringList; Command,Body,Key,Source:string; Entry:TStyleCache;
begin
  if Registry=nil then begin
    ReleaseRegistry;
    FRegistry:=TMacroRegistry.Create; FRegistryOwner:=TStyleRegistry.Create(FRegistry);
    FRegistry.Load(Input,Directory); Registry:=FRegistry; Source:=Input;
  end else Source:=ActiveTeXSource(Input,Registry.Engine);
  Key:=IncludeTrailingPathDelimiter(ExpandFileName(Directory))+#0+Registry.Engine+#0+Source+#0+IntToStr(Registry.Revision);
  for I:=StyleCache.Count-1 downto 0 do begin
    Entry:=TStyleCache(StyleCache[I]);
    if Entry.Key=Key then begin Assign(Entry.Styles,True); Exit; end;
  end;
  FNames.Text:='partname=Part'#10'chaptername=Chapter'#10'figurename=Figure'#10'tablename=Table';
  FVisited.Clear; FReadBytes:=0; FDirectory:=Directory;
  FBaseText:=InitialTextStyle(Source,Directory,Registry.Engine,Registry);
  if Registry<>FRegistry then begin
    ReleaseRegistry;
    FRegistry:=Registry.Clone; FRegistryOwner:=TStyleRegistry.Create(FRegistry);
  end;
  FHasChapters:=FRegistry.Sections.Chapters or (FRegistry.Find('chapter')<>nil); FNumberDepth:=3-Ord(FHasChapters);
  FIndentFirst:=False; FTheoremSpacing:=thmList;
  for I:=0 to High(FHeadings) do begin
    H:=Default(THeadingFormat); H.Shape:='hang'; H.Format:='\normalfont\bfseries'; H.LabelCode:='\the'+SectionNames[I]; H.NumberCode:=H.LabelCode; H.Separator:='1em';
    H.IndentAfter:=(I=0) and FHasChapters;
    case I of
      0:begin
        H.Format:=H.Format+'\huge'; H.Shape:='display';
        H.NameBefore:='\partname~'; H.LabelCode:=H.NameBefore+H.NumberCode;
      end;
      1:H.Format:=H.Format+'\huge';
      2:begin H.Format:=H.Format+'\Large'; H.Above:='-3.5ex'; H.Below:='2.3ex'; end;
      3,4:begin
        if I=3 then H.Format:=H.Format+'\large' else H.Format:=H.Format+'\normalsize';
        H.Above:='-3.25ex'; H.Below:='1.5ex';
      end;
      5,6:begin
        H.Format:=H.Format+'\normalsize'; H.Shape:='runin'; H.IndentAfter:=True;
        H.Above:='3.25ex'; H.Below:='-1em'; if I=6 then H.Left:='\parindent';
      end;
    end;
    M:=FRegistry.Find(SectionNames[I]);
    if M<>nil then ReadStartSection(M.Body,FBaseText.Points,H);
    FHeadings[I]:=H; FStarred[I]:=H;
  end;
  Names:=TStringList.Create;
  try
    FRegistry.Names(Names);
    for Command in Names do begin
      Body:=Copy(Command,2,MaxInt);
      if ((Copy(Body,Length(Body)-3,4)='name') or (Pos('fnum@',Body)=1)) then begin
        M:=FRegistry.Find(Body);
        if (M<>nil) and (Pos('hyperref',M.PackageSource)=0) then FNames.Values[Body]:=M.Body;
      end;
    end;
  finally Names.Free; end;
  Scan(Source,Directory,True);
  if FRegistry.Sections.Enabled then FNumberDepth:=FRegistry.Sections.NumberDepth;
  PrepareNumberFormats;
  if Length(Source)<=65536 then begin
    Entry:=TStyleCache.Create; Entry.Key:=Key; Entry.Styles:=TTeXStyles.Create; Entry.Styles.Assign(Self,True);
    if StyleCache.Count>=4 then StyleCache.Delete(0); StyleCache.Add(Entry);
  end;
end;
procedure TTeXStyles.Apply(const Source:string; Imports:Boolean; State:PSectionState);
var Active:string;
begin
  if FRegistry=nil then Exit;
  Active:=Source;
  if Imports then Active:=ActiveTeXSource(Source,FRegistry.Engine);
  if Imports or ContainsTeXDefinitions(Active,FRegistry) then begin
    OwnRegistry;
    if State<>nil then FRegistry.Sections:=State^;
    FRegistry.ApplyDefinitions(Active);
  end;
  Scan(Active,FDirectory,Imports);
end;
function TTeXStyles.CounterRegistry:TMacroRegistry;
begin OwnRegistry; FRegistry.TrackDocumentCounters; Result:=FRegistry; end;
function TTeXStyles.BoxPoints(Metric:TBoxMetric; Local:TMacroRegistry):Double;
var Values:PLengthContext;
begin
  Values:=RegistryLengths(Local);
  if (Values=nil) or not (Metric in Values^.Modified) then Values:=RegistryLengths(FRegistry);
  if Values=nil then Exit(0);
  Result:=Values^.Values[Metric]/ScaledPointsPerPoint;
end;
function TTeXStyles.ArrayStretch(Local:TMacroRegistry):Double;
var M:TMacroInfo; Format:TFormatSettings;
begin
  M:=nil;
  if Local<>nil then M:=Local.Find('arraystretch');
  if ((M=nil) or (M.PackageSource<>'')) and (FRegistry<>nil) then M:=FRegistry.Find('arraystretch');
  if M=nil then Exit(1);
  Format:=DefaultFormatSettings; Format.DecimalSeparator:='.';
  Result:=EnsureRange(StrToFloatDef(M.Body,1,Format),0.1,1000);
end;
procedure TTeXStyles.Assign(Other:TTeXStyles; CopyImports:Boolean);
begin
  if Other=Self then Exit;
  FHeadings:=Other.FHeadings; FStarred:=Other.FStarred; FNames.Assign(Other.FNames);
  FNumberFormats:=Other.FNumberFormats; FNumberRevision:=Other.FNumberRevision;
  FDirectory:=Other.FDirectory; FBaseText:=Other.FBaseText; FReadBytes:=Other.FReadBytes; FHasChapters:=Other.FHasChapters; FNumberDepth:=Other.FNumberDepth;
  FIndentFirst:=Other.FIndentFirst; FTheoremSpacing:=Other.FTheoremSpacing;
  if CopyImports then FVisited.Assign(Other.FVisited) else FVisited.Clear;
  ReleaseRegistry; FRegistry:=Other.FRegistry; FRegistryOwner:=Other.FRegistryOwner;
  if FRegistryOwner<>nil then FRegistryOwner.Retain;
end;
function TTeXStyles.Heading(const Name:string; Starred:Boolean):THeadingFormat;
var I:Integer;
begin
  I:=SectionIndex(Name); Result:=Default(THeadingFormat); if I<0 then Exit;
  if Starred then Result:=FStarred[I] else Result:=FHeadings[I];
  Result.IndentAfter:=Result.IndentAfter or FIndentFirst;
  if Starred then Result.LabelCode:='';
end;
function TTeXStyles.HeadingNumber(const State:TSectionState; const Name:string):string;
var Index:Integer;
begin
  Result:=''; Index:=SectionIndex(Name); if Index<0 then Exit;
  PrepareNumberFormats; Result:=RenderSectionFormat(FNumberFormats[Index],State);
  if (Pos('\',Result)>0) or (Pos('{',Result)>0) or (Pos('~',Result)>0) then Result:=Text(Result,'','');
end;
procedure TTeXStyles.PrepareNumberFormats;
var I:Integer;
begin
  if (FRegistry=nil) or (FNumberRevision=FRegistry.Revision) then Exit;
  for I:=0 to High(SectionNames) do FNumberFormats[I]:=CompileSectionFormat('\the'+SectionNames[I],FRegistry,FHasChapters);
  FNumberRevision:=FRegistry.Revision;
end;
function TTeXStyles.HeadingLabel(const Code:string; const State:TSectionState; Registry:TMacroRegistry):string;
var I:Integer;
begin
  if (Registry<>nil) and ((FRegistry=nil) or (Registry.Revision<>FRegistry.Revision)) then
    Exit(Text(ExpandSectionCounters(Code,State,Registry),'',''));
  for I:=0 to High(SectionNames) do if Code='\the'+SectionNames[I] then Exit(HeadingNumber(State,SectionNames[I]));
  Result:=Text(ExpandSectionCounters(Code,State,FRegistry),'','');
end;
function TTeXStyles.BibliographyTitle:string;
begin
  if FHasChapters then Result:=Name('bibname','Bibliography')
  else Result:=Name('refname','References');
end;
function TTeXStyles.Name(const Command,Default:string):string;
begin
  Result:=FNames.Values[Command]; if Result='' then Exit(Default);
  Result:=Text(Result,'',''); if Result='' then Result:=Default;
end;
function TTeXStyles.Expand(const Code,Counter,Number:string; Depth:Integer):string;
var P,A,N:Integer; Command,Value:string; M:TMacroInfo;
begin
  Result:=''; if (Depth>16) or (Length(Code)>8192) or (FExpansionBudget<=0) then Exit;
  Dec(FExpansionBudget); P:=1;
  while (P<=Length(Code)) and (Length(Result)<8192) do begin
    if Code[P]='%' then begin P:=TeXLineEnd(Code,P); Continue; end;
    if Code[P]<>'\' then begin Result:=Result+Code[P]; Inc(P); Continue; end;
    A:=P; Command:=ReadTeXCommand(Code,P);
    if Command='the'+Counter then begin Result:=Result+Number; SkipTeXSpace(Code,P); Continue; end;
    if (Command='arabic') or (Command='roman') or (Command='Roman') or (Command='alph') or (Command='Alph') or (Command='chinese') then begin
      Value:=Trim(ReadTeXGroup(Code,P,'{','}')); N:=StrToIntDef(Number,0);
      if Value=Counter then begin
        Value:=Number; if Command<>'arabic' then Value:=FormatTeXCounter(N,Command);
        Result:=Result+Value;
      end;
      Continue;
    end;
    Value:=FNames.Values[Command];
    if Value<>'' then begin Result:=Result+Expand(Value,Counter,Number,Depth+1); Continue; end;
    M:=FRegistry.Find(Command);
    if (M<>nil) and M.Expandable and (M.ArgCount=0) and (M.Body<>'\'+Command) then begin
      Result:=Result+Expand(M.Body,Counter,Number,Depth+1); Continue;
    end;
    Result:=Result+Copy(Code,A,P-A);
  end;
end;
function TTeXStyles.Text(const Code,Counter,Number:string):string;
var S,Command,Value:string; P:Integer;
begin
  Result:=''; if FTextDepth>=32 then Exit;
  Inc(FTextDepth);
  try
  if FTextDepth=1 then FExpansionBudget:=256;
  S:=Expand(Code,Counter,Number,0); P:=1;
  while P<=Length(S) do begin
    if S[P]='\' then begin
      Command:=ReadTeXCommand(S,P);
      if (Command='quad') or (Command='qquad') or (Command='space') or (Command='nobreakspace') or (Command=' ') then Result:=Result+' '
      else if (Command='{') or (Command='}') or (Command='%') or (Command='#') or (Command='&') then Result:=Result+Command
      else if (Command='textbf') or (Command='textit') or (Command='emph') or (Command='MakeUppercase') then begin
        Value:=ReadTeXGroup(S,P,'{','}'); Value:=Text(Value,Counter,Number); if Command='MakeUppercase' then Value:=UpperCase(Value); Result:=Result+Value;
      end else if (Command='color') or (Command='textcolor') then begin ReadTeXGroup(S,P,'[',']'); ReadTeXGroup(S,P,'{','}'); end;
      Continue;
    end;
    if S[P]='~' then Result:=Result+' ' else if not (S[P] in ['{','}']) then Result:=Result+S[P]; Inc(P);
  end;
  Result:=Trim(Result);
  finally Dec(FTextDepth); end;
end;
function TTeXStyles.Caption(const Kind,Number:string):string;
var Code:string;
begin
  Code:=FNames.Values['fnum@'+Kind]; if Code='' then Code:='\'+Kind+'name\nobreakspace\the'+Kind;
  Result:=Text(Code,Kind,Number);
end;
function TTeXStyles.StandardDefinition(const Name:string):Boolean;
begin
  Result:=(FRegistry=nil) or UsesStandardDefinition(FRegistry.Find(Name));
end;
function TTeXStyles.Style(const Code:string; TextStyle:PTeXTextStyle):THeadingStyle;
var S,Command,Value,Model:string; P:Integer; Local:TTeXTextStyle;
begin
  Result:=Default(THeadingStyle);
  FExpansionBudget:=256; S:=Expand(Code,'','',0);
  if TextStyle=nil then begin Local:=FBaseText; TextStyle:=@Local; end;
  ApplyTextStyle(TextStyle^,S,FDirectory);
  with TextStyle^ do begin
    Result.Points:=Points; Result.Bold:=(Series='b') or (Series='bx');
    Result.Italic:=(Pos('it',Shape)>0) or (Pos('sl',Shape)>0);
    if Family=Sans then Result.Family:='sf' else if Family=Mono then Result.Family:='tt' else Result.Family:='rm';
  end;
  P:=1;
  while P<=Length(S) do begin
    if S[P]<>'\' then begin Inc(P); Continue; end;
    Command:=ReadTeXCommand(S,P);
    case Command of
      'centering','filcenter':begin Result.Alignment:=paCentered; Result.HasAlignment:=True; end;
      'raggedleft','filleft':begin Result.Alignment:=paRaggedLeft; Result.HasAlignment:=True; end;
      'raggedright','filright':begin Result.Alignment:=paRaggedRight; Result.HasAlignment:=True; end;
      'color':begin
        Model:=ReadTeXGroup(S,P,'[',']'); Value:=ReadTeXGroup(S,P,'{','}'); Result.HasColor:=True;
        if Model='HTML' then Result.Color:=StrToIntDef('$'+Value,0)
        else case Value of
          'red':Result.Color:=$FF0000; 'green':Result.Color:=$00FF00; 'blue':Result.Color:=$0000FF;
          'gray':Result.Color:=$808080; 'white':Result.Color:=$FFFFFF; 'black':Result.Color:=0;
          else Result.HasColor:=False;
        end;
      end;
    end;
  end;
end;
initialization
  StyleCache:=TObjectList.Create(True);
finalization
  StyleCache.Free;
end.
