unit TeXMacros;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Contnrs, TeXDimensions, TeXHyphenation;
const SectionNames:array[0..6] of string=('part','chapter','section','subsection','subsubsection','paragraph','subparagraph');
  DocumentCounterNames:array[0..6] of string=('equation','footnote','framenumber','figure','table','page','mpfootnote');
  TextFormats='emph textbf textit textsl textsc textsf texttt textrm textup textmd textnormal textulc textsw textssc underline';
  CoreTextCommands='TeX LaTeX LaTeXe ensuremath mbox fbox label ref pageref cite input include verb '+
    'newline noindent indent hspace vspace footnote footnotemark footnotetext marginpar '+
    'hangindent hangafter parshape parindent parskip leftskip rightskip parfillskip '+
    'sloppy fussy emergencystretch pretolerance tolerance hyphenation hyphenpenalty '+
    'fontencoding fontfamily fontseries fontseriesforce fontshape fontshapeforce fontsize selectfont usefont '+
    'bfseries mdseries itshape slshape scshape upshape sscshape swshape ulcshape normalfont rmfamily sffamily ttfamily '+
    'tiny scriptsize footnotesize small normalsize large Large LARGE huge Huge linespread frenchspacing nonfrenchspacing';
  ScriptParameters=['e','E'];
  OptionalParameters=['o','O','d','D']+ScriptParameters;
  FlagParameters=['s','t'];
  DelimitedParameters=['d','D','r','R'];
  SpecialParameters=OptionalParameters+FlagParameters+DelimitedParameters+['p'];
type
  TTeXTheoremArguments=record
    Name,Shared,Title,Within:string;
    Starred:Boolean;
  end;
  TTeXPreambleItem=record
    Theorem:TTeXTheoremArguments;
    Start:Integer;
    Name,Options,Argument:string;
    HasOptions,Complete:Boolean;
  end;
  TTeXHeader=record
    ClassAt,BeginAt,Size:Integer;
  end;
  TDocumentCounterValues=array[0..High(DocumentCounterNames)] of Integer;
  TTeXArgumentValues=array[1..9] of string;
  TTeXArgumentSet=set of 1..9;
  PTeXArgumentValues=^TTeXArgumentValues;
  TDocumentParameter=record
    Kind:Char;
    ObeySpaces:Boolean;
    Number,GroupFirst,GroupLast:Byte;
    Opening,Closing,DefaultValue,Spec:string;
    DefaultStart,DefaultEnd:Integer;
  end;
  TDocumentParameters=array of TDocumentParameter;
  TArgumentRange=record
    Opening,First,After,Finish:Integer;
  end;
  TSectionState=record
    Values:array[0..6] of Integer;
    NumberDepth:Integer;
    Chapters,MainMatter,Appendix,Enabled:Boolean;
  end;
  PSectionState=^TSectionState;
  TTeXConditionalMode=(cmUnspecified,cmVertical,cmText,cmDisplayMath,
    cmInternalVertical,cmRestrictedText,cmMath);
  { Offsets belong to a single pass over one source string. }
  TUnclosedTests=array of Integer;
  PUnclosedTests=^TUnclosedTests;
  TTeXIntegerOperation=(ioDeclare,ioAllocate,ioBind,ioSet,ioAdd,ioStep,ioMultiply,ioDivide);
  TTeXRegisterAssignment=record
    Operation:TTeXIntegerOperation;
    Kind:TQuantityKind;
    Command,Name,Operand,Parent:string;
    Global:Boolean;
  end;
  TMacroInfo = class
  private
    FReferences:Integer;
    FParameters:TDocumentParameters;
  public
    Name, Signature, Body, DefaultArgument, CounterRegister: string;
    ArgCount: Integer;
    RegisterKind:TQuantityKind;
    OptionalFirst: Boolean;
    PackageSource,GlyphFont,GlyphPlan,MathGlyphPlan,SymbolClass,NativeName,PreviewAdapter,PreviewName,DelimiterFont:string;
    GlyphCode,DelimiterCode:Integer;
    Expandable,Undefined,ProtectExpansion,DelimitedArguments,IsRegister:Boolean;
    procedure SetSignature(const Spec:string; const Parsed:TDocumentParameters=nil);
    function Parameter(Index:Integer):TDocumentParameter;
    function InvocationParameter(Index:Integer; const Source:string; Position,Limit:Integer;
      var Seen:TTeXArgumentSet):TDocumentParameter;
    function HasLinkedDefaults:Boolean; inline;
    function ResolveDefaults(var Values:TTeXArgumentValues; Missing:TTeXArgumentSet;
      out Defaults:TTeXArgumentValues):Boolean;
    function ReadFixedSuffix(const Source:string; var P:Integer; Limit:Integer):Boolean;
    function ReadArguments(const Source:string; var P:Integer; out Values:TTeXArgumentValues):Boolean;
    function ArgumentTemplate(IncludeOptional:Boolean; out First:Integer):string;
    constructor Create;
    procedure Retain;
    procedure Release;
  end;
  TDelimiterMacro=class(TMacroInfo)
    Parts:record Prefix,Opening,Closing,Suffix:string; end;
    function ReadModifier(const S:string; var P:Integer; Limit:Integer):string;
    function SizedBody(const Modifier:string):string;
  end;
  TEnvironmentMacro=class(TMacroInfo)
    Closing:string;
    CapturesBody:Boolean;
    function HeaderCount:Integer; inline;
  end;
  TMathSizeRule=array[0..3] of string;
  TMathSizeRules=array of TMathSizeRule;
  TMacroRegistry = class
  private type
    TDefinitions=class(TStringList)
    public
      References:Integer;
      constructor Create(Source:TDefinitions=nil);
      procedure Release;
    end;
  private
    FItems:TDefinitions;
    FVisited,FTheorems,FEnvironments,FImports,FImportOptions:TStringList;
    FSymbolFonts,FSavedBoxes:TStringList;
    FRegisters,FCounterParents:TStringList;
    FLengths:TLengthContext;
    FMathSizes:TMathSizeRules;
    FHyphenation:THyphenExceptions;
    FReadBytes,FOperandDepth:Integer;
    FSourceDirectory,FEngine,FClassOptions:string;
    FSections:TSectionState;
    FLastHeading:ShortInt;
    FDocumentCounters:TDocumentCounterValues;
    FRevision:QWord;
    FPresentation,FAMSMath,FScaledExtension,FHasRegisters,FHasSwitches,FTrackDocumentCounters:Boolean;
    FLeftTags,FFlushMath:Boolean;
    FShortVerbs:TSysCharSet;
    procedure DefinitionsChanged;
    procedure Scan(const Input, Directory: string; Depth: Integer; const PackagePath:string=''; Scopes:TObjectList=nil; const Folders:TStringArray=nil);
    procedure Store(Info:TMacroInfo; BuiltIn:Boolean=False);
    function ApplySwitch(const Source:string; var Position:Integer; Scopes:TList):Boolean;
    procedure AssignDefinitions(Other:TMacroRegistry);
    function ProjectSource(const Path:string):Boolean;
    procedure AddImportOptions(const Name,Options:string);
    function HasOptions(const Name,Requested:string):Boolean;
    function ExpandDefinitionBody(const Body:string; out Expanded:string; IntegerOutput:PInteger=nil):Boolean;
    function IntegerValue(const Name:string; out Value:Integer):Boolean;
    function RegisterKey(const Name:string; Kind:PQuantityKind=nil):string;
    function LookupQuantity(const Name,Source:string; var Position:Integer; out Value:TTeXQuantity):Boolean;
    function LengthValue(const Key:string; Kind:TQuantityKind; out Value:TTeXQuantity):Boolean;
    procedure SaveRegister(const Key,Value:string);
    function RegisterValue(const Name:string; out Value:Integer):Boolean;
    function SectionRegister(const Name:string):Integer;
    function DocumentRegister(const Name:string):Integer;
    function DefaultSectionOutput(const Name:string):Boolean;
    function SectionOutput(const Name:string):string;
    procedure ResetCounterChildren(const Parent:string; Scopes:TList; Depth:Integer=0);
    function FreezeBox(const Value:string; Depth:Integer=0):string;
  public
    procedure InstallPackagePreview(const Name,Path:string);
    constructor Create;
    destructor Destroy; override;
    procedure Load(const Source, Directory: string; const Engine:string='pdflatex');
    procedure ApplyBody(const Source,Directory:string; HeaderSize:Integer);
    function Clone:TMacroRegistry;
    procedure Assign(Other:TMacroRegistry);
    procedure ApplyDefinitions(const Source:string);
    procedure ApplyDefinition(const Source:string; Scopes:TList);
    function SavedBox(const Name:string):string;
    function Find(const Name: string): TMacroInfo;
    function FindEnvironment(const Name:string):TEnvironmentMacro;
    function ReplacementBody(Info:TMacroInfo; const Modifier:string=''):string;
    function IsDefined(const Name:string):Boolean;
    procedure HeadingNames(Dest:TStrings);
    function HasImport(const FileName:string):Boolean;
    function ReadRegisterOutput(const Source:string; var Position:Integer; out Value:string):Boolean;
    procedure TrackDocumentCounters;
    procedure ApplyRegister(const Assignment:TTeXRegisterAssignment; Scopes:TList=nil);
    function CounterValue(const Name:string):Integer;
    function CounterRepresentation(const Name,Default:string):string;
    function AdvanceSection(const Name:string; Starred:Boolean; Scopes:TList):Boolean;
    procedure ApplySectionControl(const Name:string; Scopes:TList);
    function RequiresLiteralArguments(const Name:string):Boolean;
    procedure Names(Dest:TStrings; ProjectOnly:Boolean=False);
    procedure EnvironmentNames(Dest:TStrings);
    function IsTheorem(const Name:string):Boolean;
    property Revision:QWord read FRevision;
    property Sections:TSectionState read FSections write FSections;
    property DocumentCounterValues:TDocumentCounterValues read FDocumentCounters;
    property Lengths:TLengthContext read FLengths;
    property Engine:string read FEngine;
    property Presentation:Boolean read FPresentation;
    property ShortVerbs:TSysCharSet read FShortVerbs;
    property MathSizes:TMathSizeRules read FMathSizes;
    property Hyphenation:THyphenExceptions read FHyphenation;
    property ScaledExtension:Boolean read FScaledExtension;
    property AMSMath:Boolean read FAMSMath;
    property LeftTags:Boolean read FLeftTags;
    property FlushMath:Boolean read FFlushMath;
  end;
function RegistryLengths(Registry:TMacroRegistry):PLengthContext; inline;
function TopLevelDelimiter(const Source:string; Delimiter:Char; Start:Integer=1):Integer;
function NextTeXListItem(const Source:string; var Position:Integer):string;
function TeXListContains(const Source,Item:string):Boolean;
function SplitTeXOption(const Item:string; out Key,Value:string):Boolean;
function ReadTeXRuleDimension(const Source:string; var Position:Integer; out Name,Value:string):Boolean;
function IsPrimitiveBox(const Name:string):Boolean;
function ReadTeXBoxDimension(const Source:string; var Position:Integer; out Name,Value:string):Boolean;
function ReadTeXGroup(const S:string; var P:Integer; OpenChar,CloseChar:Char; Literal:Boolean=False;
  Closed:PBoolean=nil; Limit:Integer=MaxInt):string;
function ReadTeXArgument(const Source:string; var Position:Integer; Literal:Boolean=False):string;
function IsDocumentCommand(const Cmd:string):Boolean;
function IsPrimitiveDefinition(const Command:string):Boolean; inline;
function IsCommandDeclaration(const Cmd:string):Boolean;
function DocumentParameters(const Spec:string; CaptureSpec:Boolean=False):TDocumentParameters;
function ReadParameterRange(const Source:string; Position,Limit:Integer; const Arg:TDocumentParameter;
  out Span:TArgumentRange; Literal:Boolean=False):Boolean;
function ParameterDefault(const Arg:TDocumentParameter):string;
function TeXLineEnd(const Source:string; Position:SizeInt; Limit:SizeInt=High(SizeInt)):SizeInt;
procedure SkipTeXSpace(const S: string; var P: Integer);
function StripTeXComments(const S:string):string;
function ReadTeXCommand(const S: string; var P: Integer): string;
function ReadBodyCommand(const S:string; var P:Integer):string;
function SkipURLTarget(const Source,Command:string; var P:Integer):Boolean;
{ Advance past a command outside comments, definitions and verbatim material.
  Start, when supplied, receives the one-based position of the backslash. }
function ReadVisibleCommand(const Source:string; var P:Integer; out Command:string):Boolean;
function NextTeXCommand(const Source:string; var P:Integer; out Command:string; Start:PInteger=nil;
  const ShortVerbs:TSysCharSet=[]):Boolean;
function EndsTeXControlWord(const Text:string; Offset:SizeInt=High(SizeInt)):Boolean;
function SubstituteTeXParameters(const Template:string; const Arguments:array of string;
  out Expanded:string; Limit:Integer=65536; TestValues:PTeXArgumentValues=nil; SeparateEnd:Boolean=True):Boolean;
function SkipTeXBibResource(const S:string; var P:Integer):Boolean;
function ReadTeXDefinitionCommand(const Source:string; var Position:Integer; out GlobalDefinition:Boolean):string;
function ReadPrimitiveParameters(const Source:string; var P:Integer; out Count:Integer):Boolean;
function PrimitiveParameter(const Spec:string; Index:Integer):TDocumentParameter;
function ReadTeXDefinition(const S:string; var P:Integer):Boolean;
function ReadTeXRegisterAssignment(const Source:string; var Position:Integer; out Assignment:TTeXRegisterAssignment;
  Registry:TMacroRegistry=nil; Projection:Boolean=False):Boolean;
function SkipTeXRegisterOutput(const Source:string; var Position:Integer; Registry:TMacroRegistry=nil):Boolean;
function ResolveIntegerOperand(const Operand:string; Registry:TMacroRegistry; out Number:Integer):Boolean;
function ReadTeXDeclaration(const Source:string; var Position:Integer; Registry:TMacroRegistry=nil; Layout:PBoolean=nil):Boolean;
function ReadTeXSwitch(const Source:string; var Position:Integer; Registry:TMacroRegistry):Boolean;
function ReadTheoremArguments(const S:string; var P:Integer; out Args:TTeXTheoremArguments):Boolean;
function ReadTeXTheoremDefinition(const S:string; var P:Integer):Boolean;
function ContainsTeXDefinitions(const S:string; Registry:TMacroRegistry=nil; Headings:Boolean=False):Boolean;
function TeXDefinitionName(const S:string; Registry:TMacroRegistry=nil):string;
procedure ReadPackageDeclaration(const Source:string; var P:Integer; out Options,Names:string);
function IsPackageCommand(const Name:string):Boolean; inline;
function NextPreambleItem(const Source:string; var P:Integer; out Item:TTeXPreambleItem):Boolean;
function TeXHeader(const Source:string; ClassOnly:Boolean=False):TTeXHeader;
function TeXHeaderLength(const Source:string):Integer;
function PreambleInsertionPoint(const Source:string):Integer;
function TeXStylePreamble(const Source:string):string;
function DocumentCounterIndex(const Name:string):Integer;
function IsKernelLogo(const Name:string):Boolean; inline;
function TeXLogoName(const Token:string):string;
function UsesStandardDefinition(Info:TMacroInfo):Boolean;
function TeXContextDeclarations(const Source:string; OpenScopes:Boolean=False; ReplayMacros:Boolean=False):string;
function TeXPackageFont(const Encoding,Family,Directory:string):string;
function IsTeXVerbatimEnvironment(const Name:string):Boolean;
function IsInlineLiteral(const Command:string):Boolean;
procedure SkipInlineOptions(const Source,Command:string; var P:Integer; Limit:Integer=MaxInt);
function ReadInlineLiteral(const Source,Command:string; var P:Integer; out First,After:Integer; Limit:Integer=MaxInt):Boolean;
function TextStyleArity(const Command:string):Integer;
function IsTextFormat(const Name:string):Boolean;
function SkipTeXLiteral(const Source:string; var Position:Integer):Boolean;
function ShortVerbDelimiters(const Preamble:string):TSysCharSet;
function ShortVerbEnd(const Source:string; Start,Limit:Integer):Integer;
function SkipShortVerb(const Source:string; var P:Integer):Boolean;
function MaskShortVerbs(const Source:string; const Delimiters:TSysCharSet):string;
function EngineConditional(const Command,Engine:string; out Value:Boolean):Boolean;
function ReadEngineConditional(const Source,Engine:string; var Position:Integer; out First,After:Integer;
  Registry:TMacroRegistry=nil; Mode:TTeXConditionalMode=cmUnspecified; Unclosed:PUnclosedTests=nil):Boolean;
function ActiveTeXSource(const Source,Engine:string; const ShortVerbs:TSysCharSet=[]; HeaderLength:Integer=0):string;
function SkipTeXConditional(const Source:string; var Position:Integer; Unclosed:PUnclosedTests=nil;
  const ShortVerbs:TSysCharSet=[]):Boolean;
function SelectTeXBranch(var Source:string; var Position:Integer; Registry:TMacroRegistry;
  Mode:TTeXConditionalMode=cmUnspecified; Unclosed:PUnclosedTests=nil):Boolean;
implementation
uses TeXInputs, TeXDocumentMetrics, StrUtils, TeXPackageSources, TeXFontData, TeXPackagePreview, TeXSymbolRuns, RegExpr, TeXFontConfig,
  BeamerModel, ExtensionSyntax, TeXSectioning, MathCommands, BundledTeX, Math, SourceBuffers;
type TRegistryCache=class
  Key:string;
  Registry:TMacroRegistry;
  Stamps:TStringList;
  destructor Destroy; override;
end;
var RegistryCache:TObjectList; RegistryRevision,CountAllocation:QWord;
{$I texconditionals.inc}
function RegistryLengths(Registry:TMacroRegistry):PLengthContext;
begin if Registry=nil then Result:=nil else Result:=@Registry.FLengths; end;
function IsKernelLogo(const Name:string):Boolean;
begin Result:=(Name='TeX') or (Name='LaTeX') or (Name='LaTeXe'); end;
function TeXLogoName(const Token:string):string;
var P:Integer; Name:string; Closed:Boolean;
begin
  Result:='';
  if (Length(Token)<4) or (Token[1]<>'\') or not (Token[2] in ['T','L','h','H']) then Exit;
  P:=1; Name:=ReadTeXCommand(Token,P);
  if IsKernelLogo(Name) then begin
    if (P>Length(Token)) or (Copy(Token,P,MaxInt)='{}') then Result:=Name;
  end else if (Name='hologo') or (Name='Hologo') then begin
    Name:=ReadTeXGroup(Token,P,'{','}',False,@Closed);
    if not Closed or (P<=Length(Token)) then Exit;
    case Name of
      'TeX','LaTeX','LaTeXe','Xe','XeTeX','XeLaTeX','pdfTeX','pdfLaTeX','LuaTeX','LuaLaTeX',
      'AmS','AmSTeX','AmSLaTeX','BibTeX','MiKTeX','teTeX','plainTeX':Result:=Name;
    end;
    if (Result<>'') and (Token[2]='H') then Result[1]:=UpCase(Result[1]);
  end;
end;
function UsesStandardDefinition(Info:TMacroInfo):Boolean;
begin
  Result:=(Info=nil) or (not Info.IsRegister and
    ((Info.PackageSource<>'') or (not Info.Expandable and not Info.Undefined)));
end;
function TextStyleArity(const Command:string):Integer;
begin
  case Command of
    'rm','sf','tt','bf','it','sl','sc','bfseries','mdseries','itshape','slshape','scshape','upshape',
    'sscshape','swshape','ulcshape','normalfont','rmfamily','sffamily','ttfamily','selectfont',
    'tiny','scriptsize','footnotesize','small','normalsize','large','Large','LARGE','huge','Huge',
    'songti','heiti','fangsong','kaishu','lishu','youyuan','frenchspacing','nonfrenchspacing':Result:=0;
    'CJKfamily','zihao','ziju','fontfamily','fontseries','fontseriesforce','fontshape','fontshapeforce',
    'fontencoding','linespread':Result:=1;
    'fontsize':Result:=2;
    'usefont':Result:=4;
    else Result:=-1;
  end;
end;
function IsTextFormat(const Name:string):Boolean;
begin
  Result:=(Length(Name)>=4) and (Name[1] in ['t','e','u']) and
    (Pos(' ',Name)=0) and (Pos(' '+Name+' ',' '+TextFormats+' ')>0);
end;
function IsTeXVerbatimEnvironment(const Name:string):Boolean;
begin
  Result:=(Name='verbatim') or (Name='verbatim*') or (Name='Verbatim') or (Name='Verbatim*') or
    (Name='BVerbatim') or (Name='LVerbatim') or (Name='SaveVerbatim') or (Name='VerbatimOut') or
    (Name='lstlisting') or (Name='minted') or (Name='codeexample') or
    (Name='filecontents') or (Name='filecontents*') or (ExtensionCodeLanguage(Name)<>'');
end;
function IsInlineLiteral(const Command:string):Boolean;
begin Result:=(Command='verb') or (Command='Verb') or (Command='lstinline') or (Command='mintinline'); end;
function SkipURLTarget(const Source,Command:string; var P:Integer):Boolean;
begin
  { A percent sign in a URL is literal. The caption of a link remains TeX. }
  if Command='href' then ReadTeXGroup(Source,P,'[',']')
  else if (Command<>'url') and (Command<>'nolinkurl') then Exit(False);
  ReadTeXGroup(Source,P,'{','}',True); Result:=True;
end;
function ReadBodyCommand(const S:string; var P:Integer):string;
var AtSign,First:Integer; Name:string;
begin
  First:=P; Result:=ReadTeXCommand(S,P);
  if (Result='csname') or (Result='@nameuse') then begin
    { Keep the spelling as one editable control sequence. Resolve its value
      against the definitions active at the point of use. }
    if ReadIndirectName(S,Result,P,nil,Name) then Result:=Copy(S,First+1,P-First-1);
    Exit;
  end;
  { An @ delimiter in the document has a different catcode in package code. }
  if (Length(Result)<=4) or not (Result[1] in ['v','V','l']) then Exit;
  AtSign:=Pos('@',Result);
  if (AtSign>0) and IsInlineLiteral(Copy(Result,1,AtSign-1)) then begin
    Dec(P,Length(Result)-AtSign+1); SetLength(Result,AtSign-1);
  end;
end;
procedure SkipInlineOptions(const Source,Command:string; var P:Integer; Limit:Integer);
  procedure SkipSpaces;
  begin while (P<=Limit) and (Source[P] in [' ',#9]) do Inc(P); end;
begin
  Limit:=Min(Limit,Length(Source)); SkipSpaces;
  if (P<=Limit) and (Source[P]='*') then Inc(P);
  if Command<>'verb' then begin
    SkipSpaces;
    if (P<=Limit) and (Source[P]='[') then ReadTeXGroup(Source,P,'[',']');
    if Command='mintinline' then begin
      SkipSpaces;
      if (P<=Limit) and (Source[P]='{') then ReadTeXGroup(Source,P,'{','}');
    end;
    P:=Min(P,Limit+1); SkipSpaces;
  end;
end;
function ReadInlineLiteral(const Source,Command:string; var P:Integer; out First,After:Integer; Limit:Integer):Boolean;
var Delimiter,Size:Integer; Closed:Boolean;
begin
  Result:=IsInlineLiteral(Command);
  if not Result then Exit;
  Limit:=Min(Limit,Length(Source));
  SkipInlineOptions(Source,Command,P,Limit);
  First:=P; After:=P;
  if (P>Limit) or (Source[P] in [#10,#13]) then Exit;
  if (Source[P]='{') and ((Command='lstinline') or (Command='mintinline')) then begin
    Inc(First); ReadTeXGroup(Source,P,'{','}',True,@Closed);
    After:=Min(P-Ord(Closed),Limit+1); P:=Min(P,Limit+1); Exit;
  end;
  Delimiter:=P; Inc(P);
  while (P<=Limit) and ((Byte(Source[P]) and $C0)=$80) do Inc(P);
  Size:=P-Delimiter; First:=P;
  while (P<=Limit) and not (Source[P] in [#10,#13]) do begin
    if (Source[P]=Source[Delimiter]) and (P+Size-1<=Limit) and
       ((Size=1) or CompareMem(@Source[P],@Source[Delimiter],Size)) then begin
      After:=P; Inc(P,Size); Exit;
    end;
    Inc(P);
  end;
  After:=P;
end;
function SkipLiteralArguments(const Source,Command:string; var Position:Integer):Boolean;
var P,Q,After:Integer; Name,Ending:string;
begin
  Result:=False; P:=Position;
  if ReadInlineLiteral(Source,Command,Position,Q,After) then Exit(True);
  if Command<>'begin' then Exit; Name:=ReadTeXGroup(Source,P,'{','}');
  if not IsTeXVerbatimEnvironment(Name) then Exit;
  Ending:='\end{'+Name+'}'; Q:=PosEx(Ending,Source,P);
  if Q=0 then Position:=Length(Source)+1 else Position:=Q+Length(Ending);
  Result:=True;
end;
function SkipTeXLiteral(const Source:string; var Position:Integer):Boolean;
var P:Integer; Command:string;
begin
  if (Position<1) or (Position>=Length(Source)) or not (Source[Position+1] in ['b','v','V','l','m']) then Exit(False);
  P:=Position; Command:=ReadBodyCommand(Source,P);
  Result:=SkipLiteralArguments(Source,Command,P);
  if Result then Position:=P;
end;
function ShortVerbDelimiters(const Preamble:string):TSysCharSet;
var Item:TTeXPreambleItem; P:Integer; Token:string;
begin
  Result:=[];
  if (Pos('ltxdoc',Preamble)=0) and (Pos('ShortVerb',Preamble)=0) and (Pos('ShortInline',Preamble)=0) then Exit;
  P:=1;
  while NextPreambleItem(Preamble,P,Item) do case Item.Name of
    'begin':Break;
    'documentclass':if Trim(Item.Argument)='ltxdoc' then Include(Result,'|');
    'MakeShortVerb','DeleteShortVerb','DefineShortVerb','UndefineShortVerb',
    'lstMakeShortInline','lstDeleteShortInline':begin
      Token:=Item.Argument;
      if not Item.Complete then begin
        if Copy(Preamble,P,1)='*' then Inc(P);
        Token:=ReadTeXArgument(Preamble,P);
      end;
      if (Length(Token)=2) and (Token[1]='\') then Delete(Token,1,1);
      if (Length(Token)<>1) or (Token[1] in [#0..' ','\','{','}','%',#127..#255]) then Continue;
      if (Item.Name='DeleteShortVerb') or (Item.Name='UndefineShortVerb') or (Item.Name='lstDeleteShortInline') then
        Exclude(Result,Token[1])
      else Include(Result,Token[1]);
    end;
  end;
end;
function ShortVerbEnd(const Source:string; Start,Limit:Integer):Integer;
var P:Integer;
begin
  P:=Start+1; Limit:=Min(Limit,Length(Source));
  while (P<=Limit) and not (Source[P] in [#10,#13]) do begin
    if Source[P]=Source[Start] then Exit(P+1);
    Inc(P);
  end;
  Result:=0;
end;
function SkipShortVerb(const Source:string; var P:Integer):Boolean;
var After:Integer;
begin
  After:=ShortVerbEnd(Source,P,Length(Source));
  Result:=After>0;
  if Result then P:=After;
end;
function MaskShortVerbs(const Source:string; const Delimiters:TSysCharSet):string;
var P,Q:Integer;
begin
  { Keep byte positions stable for the document, project and math scanners. }
  Result:=Source; if Delimiters=[] then Exit;
  P:=1;
  while P<=Length(Source) do begin
    if Source[P]='%' then begin SkipTeXSpace(Source,P); Continue; end;
    if Source[P]='\' then begin
      if not SkipTeXLiteral(Source,P) and not ReadTeXDefinition(Source,P) then ReadTeXCommand(Source,P);
      Continue;
    end;
    if Source[P] in Delimiters then begin
      Q:=ShortVerbEnd(Source,P,Length(Source));
      if Q>0 then begin FillChar(Result[P],Q-P,'!'); P:=Q; Continue; end;
    end;
    Inc(P);
  end;
end;
function TopLevelDelimiter(const Source:string; Delimiter:Char; Start:Integer=1):Integer;
var P,Braces,Brackets:Integer;
begin
  Result:=0; P:=Start; Braces:=0; Brackets:=0;
  while P<=Length(Source) do begin
    if Source[P]='\' then begin if not SkipTeXLiteral(Source,P) then ReadTeXCommand(Source,P); Continue; end;
    if Source[P]='%' then begin P:=TeXLineEnd(Source,P); Continue; end;
    if (Source[P]=Delimiter) and (Braces=0) and (Brackets=0) then Exit(P);
    case Source[P] of '{':Inc(Braces); '}':if Braces>0 then Dec(Braces); '[':Inc(Brackets); ']':if Brackets>0 then Dec(Brackets); end;
    Inc(P);
  end;
end;
function NextTeXListItem(const Source:string; var Position:Integer):string;
var After:Integer;
begin
  SkipTeXSpace(Source,Position);
  After:=TopLevelDelimiter(Source,',',Position);
  if After=0 then After:=Length(Source)+1;
  Result:=Trim(Copy(Source,Position,After-Position)); Position:=After+1;
end;
function TeXListContains(const Source,Item:string):Boolean;
var P:Integer;
begin
  P:=1;
  while P<=Length(Source) do if NextTeXListItem(Source,P)=Item then Exit(True);
  Result:=False;
end;
function SplitTeXOption(const Item:string; out Key,Value:string):Boolean;
var Equal,P:Integer; Group:string;
begin
  Equal:=TopLevelDelimiter(Item,'='); Result:=Equal<>0;
  if not Result then begin Key:=Trim(Item); Value:=''; Exit; end;
  Key:=Trim(Copy(Item,1,Equal-1)); Value:=Trim(Copy(Item,Equal+1,MaxInt));
  if Copy(Value,1,1)='{' then begin
    P:=1; Group:=ReadTeXGroup(Value,P,'{','}');
    if (P>Length(Value)) and (Value[Length(Value)]='}') then Value:=Trim(Group);
  end;
end;
function ReadKeyedDimension(const Source:string; var Position:Integer; out Name,Value:string;
  const Keywords:array of string):Boolean;
var P,A:Integer; Key:string; Amount:TTeXQuantity; Lengths:TLengthContext;
begin
  Result:=False; Name:=''; Value:=''; P:=Position; SkipTeXSpace(Source,P);
  for Key in Keywords do if SameText(Copy(Source,P,Length(Key)),Key) then begin Name:=Key; Break; end;
  if Name='' then Exit;
  Inc(P,Length(Name)); SkipTeXSpace(Source,P); A:=P;
  Lengths:=FontLengths(10,345); Lengths.Put(lmTextHeight,550);
  if ReadTeXQuantity(Source,P,Lengths,qDimension,Amount,[loProjection]) then begin
    Value:=Copy(Source,A,P-A); Position:=P; Exit(True);
  end;
  while (P<=Length(Source)) and (Source[P] in ['0'..'9','.','+','-']) do Inc(P);
  SkipTeXSpace(Source,P);
  if Copy(Source,P,1)='\' then ReadTeXCommand(Source,P)
  else while (P<=Length(Source)) and (Source[P] in ['a'..'z']) do Inc(P);
  Value:=StringReplace(Trim(Copy(Source,A,P-A)),' ','',[rfReplaceAll]);
  Position:=P; Result:=True;
end;
function ReadTeXRuleDimension(const Source:string; var Position:Integer; out Name,Value:string):Boolean;
begin
  Result:=ReadKeyedDimension(Source,Position,Name,Value,['width','height','depth']);
end;
function IsPrimitiveBox(const Name:string):Boolean;
begin Result:=(Name='hbox') or (Name='vbox') or (Name='vtop'); end;
function ReadTeXBoxDimension(const Source:string; var Position:Integer; out Name,Value:string):Boolean;
begin
  Result:=ReadKeyedDimension(Source,Position,Name,Value,['to','spread']);
end;
function TeXContextDeclarations(const Source:string; OpenScopes,ReplayMacros:Boolean):string;
type TDeclarationKind=(dkText,dkMacro,dkGlobal,dkOpen,dkClose,dkHeading);
  TDeclaration=record First,Count,Scope:Integer; Kind:TDeclarationKind; end;
  TDeclarationScope=record Parent:Integer; Open,Replay:Boolean; end;
const BreakText:string=LineEnding; ScopeOpen:string='\begingroup'; ScopeClose:string='\endgroup'; EmptyTitle:string='{}';
var Declarations:array of TDeclaration; Scopes:array of TDeclarationScope; Unclosed:TUnclosedTests;
    DeclarationCount,ScopeCount,I,Size,Position:Integer; IncludeHeadings:Boolean;
  procedure AddDeclaration(First,After,Scope:Integer; Kind:TDeclarationKind=dkText);
  var Ancestor:Integer;
  begin
    if (Scope<>0) and not OpenScopes and not ReplayMacros and not (Kind in [dkGlobal,dkHeading]) then Exit;
    if ReplayMacros and (Kind in [dkGlobal,dkHeading]) then begin
      Ancestor:=Scope;
      while (Ancestor>0) and not Scopes[Ancestor].Replay do begin
        Scopes[Ancestor].Replay:=True; Ancestor:=Scopes[Ancestor].Parent;
      end;
    end;
    if DeclarationCount=Length(Declarations) then SetLength(Declarations,DeclarationCount*2+16);
    Declarations[DeclarationCount].First:=First; Declarations[DeclarationCount].Count:=After-First;
    Declarations[DeclarationCount].Scope:=Scope; Declarations[DeclarationCount].Kind:=Kind;
    Inc(DeclarationCount);
  end;
  procedure Project(First,Limit,InitialScope,ConditionalDepth:Integer);
  var P,A,Q,I,Arguments,ActiveFirst,ActiveAfter:Integer;
      Scope,BeforeBranch:Integer; Command,Environment,MathMode:string; Font:TDocumentFont;
      Parts:TTeXConditionalParts; GlobalDefinition,Starred:Boolean; Assignment:TTeXRegisterAssignment;
    procedure OpenScope;
    begin
      if OpenScopes or ReplayMacros then begin
        Inc(ScopeCount);
        if ScopeCount>=Length(Scopes) then SetLength(Scopes,ScopeCount*2+16);
        Scopes[ScopeCount].Parent:=Scope; Scopes[ScopeCount].Open:=True; Scope:=ScopeCount;
        if ReplayMacros then AddDeclaration(0,Length(ScopeOpen),Scope,dkOpen);
      end else Inc(Scope);
    end;
    procedure CloseScope;
    begin
      if Scope=InitialScope then Exit;
      if OpenScopes or ReplayMacros then begin
        if ReplayMacros then AddDeclaration(0,Length(ScopeClose),Scope,dkClose);
        Scopes[Scope].Open:=False; Scope:=Scopes[Scope].Parent;
      end
      else Dec(Scope);
    end;
    procedure MathShift(const Delimiter:string);
    begin
      if MathMode=Delimiter then begin CloseScope; MathMode:=''; end
      else if MathMode='' then begin OpenScope; MathMode:=Delimiter; end;
    end;
  begin
    P:=First; MathMode:=''; Scope:=InitialScope;
    while P<Limit do begin
      case Source[P] of
        '%':begin P:=TeXLineEnd(Source,P,Limit-1); Continue; end;
        '{':OpenScope;
        '}':CloseScope;
        '$':begin
          if Copy(Source,P,2)='$$' then begin MathShift('$$'); Inc(P); end else MathShift('$');
        end;
        '\':begin
          A:=P; Q:=P;
          if (ConditionalDepth<128) and ReadTeXConditional(Source,'pdflatex',Q,ActiveFirst,ActiveAfter,nil,@Parts,cmUnspecified,@Unclosed) and (Q<=Limit) then begin
            BeforeBranch:=DeclarationCount;
            for I:=0 to Parts.Count-1 do begin
              AddDeclaration(A,Parts.Branches[I].First,0,dkMacro);
              A:=Parts.Branches[I].After;
              Project(Parts.Branches[I].First,A,Scope,ConditionalDepth+1);
            end;
            if DeclarationCount=BeforeBranch+Parts.Count then DeclarationCount:=BeforeBranch
            else AddDeclaration(A,Q,0,dkMacro);
            P:=Q; Continue;
          end;
          Q:=P;
          if SkipTeXLiteral(Source,Q) or SkipTeXBibResource(Source,Q) or SkipTeXRegisterOutput(Source,Q) then begin P:=Q; Continue; end;
          if ReadDocumentFont(Source,Q,Font) or ReadTeXTheoremDefinition(Source,Q) then begin
            P:=Q; AddDeclaration(A,P,Scope); Continue;
          end;
          if ReadTeXDefinition(Source,Q) then begin
            P:=A; ReadTeXDefinitionCommand(Source,P,GlobalDefinition); P:=Q;
            if GlobalDefinition then AddDeclaration(A,P,Scope,dkGlobal) else AddDeclaration(A,P,Scope,dkMacro);
            Continue;
          end;
          if ReadTeXRegisterAssignment(Source,Q,Assignment,nil,True) then begin
            P:=Q;
            if Assignment.Global then AddDeclaration(A,P,Scope,dkGlobal) else AddDeclaration(A,P,Scope,dkMacro);
            Continue;
          end;
          if ReadTeXSwitch(Source,Q,nil) then begin
            P:=Q;
            if Copy(Source,A,7)='\global' then AddDeclaration(A,P,Scope,dkGlobal) else AddDeclaration(A,P,Scope,dkMacro);
            Continue;
          end;
          Command:=ReadTeXCommand(Source,P); Arguments:=TextStyleArity(Command);
          if IncludeHeadings and (MathMode='') and (SectionIndex(Command)>=0) and
            (SectionTitleAt(Source,P,Starred)>0) and not Starred then begin
            AddDeclaration(A,P,Scope,dkHeading); Continue;
          end;
          if IncludeHeadings and (Command='appendix') then begin AddDeclaration(A,P,Scope,dkGlobal); Continue; end;
          if (Command='sbox') or (Command='savebox') or (Command='newsavebox') then begin
            ReadTeXArgument(Source,P);
            if Command='savebox' then begin ReadTeXGroup(Source,P,'[',']'); ReadTeXGroup(Source,P,'[',']'); end;
            if Command<>'newsavebox' then ReadTeXGroup(Source,P,'{','}');
            AddDeclaration(A,P,Scope);
            Continue;
          end;
          if ReadSIUnitDefinition(Command,Source,P) then begin AddDeclaration(A,P,Scope); Continue; end;
          if IsTeXInputCommand(Command) then begin
            ReadTeXInput(Source,Command,P); AddDeclaration(A,P,Scope); Continue;
          end else case Command of
            'begin','end':begin
              Environment:=ReadTeXGroup(Source,P,'{','}');
              if (Environment<>'') and (Environment<>'document') then
                if Command='begin' then OpenScope else CloseScope;
            end;
            'begingroup','bgroup':OpenScope;
            'endgroup','egroup':CloseScope;
            '(':MathShift(')'); '[':MathShift(']');
            ')',']':if MathMode=Command then MathShift(Command);
            'ctexset','sisetup','tikzset','pgfplotsset','tcbset','lstset','setlist','hypersetup','arrayrulecolor',
            'graphicspath','DeclareGraphicsExtensions','includepdfset':Arguments:=1;
            'definecolor','providecolor','rowcolors':Arguments:=3;
            'DefineNamedColor','definecolorset','providecolorset':Arguments:=4;
            'colorlet':Arguments:=2;
            'lstdefinestyle','lstdefinelanguage','setlength':Arguments:=2;
            'appendix','frontmatter','mainmatter','backmatter':Arguments:=0;
            'titleformat':Arguments:=5;
            'titlespacing':Arguments:=4;
          end;
          if Arguments<0 then Continue;
          if Copy(Source,P,1)='*' then Inc(P);
          for I:=1 to Arguments do begin
            SkipTeXSpace(Source,P); if Copy(Source,P,1)='[' then ReadTeXGroup(Source,P,'[',']');
            SkipTeXSpace(Source,P);
            if Copy(Source,P,1)='{' then ReadTeXGroup(Source,P,'{','}') else begin
              Q:=P; while (P<Limit) and not (Source[P] in [' ',#9,#10,#13,'\','{','}']) do Inc(P);
              if P=Q then Break;
            end;
          end;
          if IncludeHeadings and SectionControl(Command) then AddDeclaration(A,P,Scope,dkMacro)
          else AddDeclaration(A,P,Scope);
          Continue;
        end;
      end;
      Inc(P);
    end;
  end;
  function Included(const Entry:TDeclaration):Boolean;
  begin
    if (Entry.Scope=0) or (Entry.Kind in [dkGlobal,dkHeading]) then Exit(True);
    if ReplayMacros and Scopes[Entry.Scope].Replay then Exit(Entry.Kind<>dkText);
    Result:=OpenScopes and Scopes[Entry.Scope].Open and not (Entry.Kind in [dkOpen,dkClose]);
  end;
begin
  DeclarationCount:=0; ScopeCount:=0;
  IncludeHeadings:=ReplayMacros;
  ReplayMacros:=ReplayMacros and ((Pos('\gdef',Source)>0) or (Pos('\xdef',Source)>0) or (Pos('\global',Source)>0) or
    (Pos('\setcounter',Source)>0) or (Pos('\addtocounter',Source)>0) or
    (Pos('\frontmatter',Source)>0) or (Pos('\mainmatter',Source)>0) or (Pos('\backmatter',Source)>0));
  Project(1,Length(Source)+1,0,0);
  Size:=0;
  for I:=0 to DeclarationCount-1 do with Declarations[I] do
    if Included(Declarations[I]) then Inc(Size,Count+Length(BreakText)+Ord(Kind=dkHeading)*Length(EmptyTitle));
  SetLength(Result,Size); Position:=1;
  for I:=0 to DeclarationCount-1 do with Declarations[I] do
    if Included(Declarations[I]) then begin
      case Kind of
        dkOpen:Move(ScopeOpen[1],Result[Position],Count);
        dkClose:Move(ScopeClose[1],Result[Position],Count);
        else if Count>0 then Move(Source[First],Result[Position],Count);
      end;
      Inc(Position,Count);
      if Kind=dkHeading then begin Move(EmptyTitle[1],Result[Position],Length(EmptyTitle)); Inc(Position,Length(EmptyTitle)); end;
      Move(BreakText[1],Result[Position],Length(BreakText)); Inc(Position,Length(BreakText));
    end;
end;
function TeXHeader(const Source:string; ClassOnly:Boolean):TTeXHeader;
var P:Integer; Item:TTeXPreambleItem;
begin
  Result:=Default(TTeXHeader);
  if (Pos('\documentclass',Source)=0) and (ClassOnly or (Pos('\begin',Source)=0)) then Exit;
  P:=1;
  while NextPreambleItem(Source,P,Item) do
    if (Item.Name='documentclass') and (Result.ClassAt=0) then begin
      Result.ClassAt:=Item.Start; if ClassOnly then Exit;
    end else if Item.Name='begin' then begin
      Result.BeginAt:=Item.Start; Result.Size:=P-1; Exit;
    end;
end;
function TeXHeaderLength(const Source:string):Integer;
begin
  if Pos('\begin',Source)=0 then Exit(0);
  Result:=TeXHeader(Source).Size;
end;
function PreambleInsertionPoint(const Source:string):Integer;
begin
  Result:=TeXHeader(Source).BeginAt;
  if Result=0 then Result:=Length(Source)+1;
end;
function TeXStylePreamble(const Source:string):string;
var N:Integer;
begin
  N:=TeXHeaderLength(Source);
  if (N>0) and (N<Length(Source)) then Result:=Copy(Source,1,N) else Result:=Source;
end;
destructor TRegistryCache.Destroy;
begin Registry.Free; Stamps.Free; inherited Destroy; end;
function SourceStamp(const Path,Root:string):string;
begin Result:=PreviewFileStamp(Path,Pos(Root,Path)=1); end;
function CacheValid(Entry:TRegistryCache):Boolean;
var I,P:Integer; Key,Name,Directory,Path:string;
begin
  Result:=False;
  for I:=0 to Entry.Registry.FImports.Count-1 do begin
    Key:=Entry.Registry.FImports.Names[I]; P:=Pos('|',Key);
    Directory:=Copy(Key,1,P-1); Name:=Copy(Key,P+1,MaxInt);
    Path:=Entry.Registry.FSourceDirectory+Name;
    if FileExists(Path) then Path:=ExpandFileName(Path) else Path:=ResolveTeXSource(Name,Directory);
    if Path<>Entry.Registry.FImports.ValueFromIndex[I] then Exit;
    if SourceStamp(Path,Entry.Registry.FSourceDirectory)<>Entry.Stamps[I] then Exit;
  end;
  Result:=True;
end;
function TeXPackageFont(const Encoding,Family,Directory:string):string;
var Definition:string; R:TRegExpr;
begin
  if Family='' then Exit('');
  Result:=Family+'10';
  case Family of 'cmm':Exit('cmmi10'); 'msa':Exit('msam10'); 'msb':Exit('msbm10'); end;
  Definition:=ReadTeXSource(ResolveTeXSource(Encoding+Family+'.fd',Directory));
  if Definition='' then Definition:=ReadTeXSource(ResolveTeXSource(LowerCase(Encoding+Family)+'.fd',Directory));
  if Definition='' then Exit;
  R:=TRegExpr.Create;
  try
    R.Expression:='gen\s*\*\s*([a-zA-Z][a-zA-Z0-9_-]*)';
    if R.Exec(Definition) then Exit(R.Match[1]+'10');
    R.Expression:='\b([a-zA-Z][a-zA-Z0-9_-]*10)\b';
    if R.Exec(Definition) then Exit(R.Match[1]);
    R.Expression:='\\DeclareFontShape\s*\{[^{}]+\}\s*\{[^{}]+\}\s*\{m\}\s*\{n\}\s*\{[^{}]*>\s*([a-zA-Z][a-zA-Z0-9_-]*)';
    if R.Exec(Definition) then Result:=R.Match[1];
  finally R.Free; end;
end;
function SimplePackageBody(const Body:string):Boolean;
var P,Q:Integer; Cmd:string;
begin
  Result:=Length(Body)<=8192; if not Result then Exit;
  P:=1;
  while P<=Length(Body) do begin
    if Body[P]='%' then begin P:=TeXLineEnd(Body,P); Continue; end;
    if Body[P]<>'\' then begin Inc(P); Continue; end;
    Cmd:=ReadTeXCommand(Body,P);
    Q:=P; while (Q<=Length(Body)) and (Body[Q] in ['a'..'z','A'..'Z','_',':']) do Inc(Q);
    if (Copy(Body,P,2)='__') or (Pos(':',Copy(Body,P,Q-P))>0) then Exit(False);
    if (Pos('@',Cmd)>0) or (Pos('if',Cmd)=1) or (Cmd='else') or (Cmd='fi') or
      (Cmd='csname') or (Cmd='endcsname') or (Cmd='catcode') or (Cmd='let') or
      (Cmd='def') or (Cmd='edef') or (Cmd='gdef') or (Cmd='xdef') or (Cmd='futurelet') or
      (Cmd='expandafter') or (Cmd='noexpand') or (Cmd='protect') or (Cmd='DeclareRobustCommand') or
      (Cmd='newcommand') or (Cmd='newenvironment') or (Cmd='setbox') or (Cmd='box') or
      (Cmd='hbox') or (Cmd='vbox') or (Cmd='vtop') or (Cmd='halign') or (Cmd='ialign') or
      (Cmd='raise') or (Cmd='lower') or (Cmd='advance') or (Cmd='multiply') or
      (Cmd='divide') or IsTeXInputCommand(Cmd) or (Cmd='write') or
      (Cmd='special') or (Cmd='loop') or (Cmd='repeat') or (Cmd='begingroup') or
      (Cmd='endgroup') or (Cmd='dimexpr') or (Cmd='numexpr') or (Cmd='nobreak') or
      (Cmd='penalty') or (Cmd='hskip') or (Cmd='vskip') or (Cmd='mskip') or
      (Cmd='kern') or (Cmd='mkern') or (Cmd='nonscript') or (Cmd='leavevmode') or
      (Cmd='unhbox') or (Cmd='unhcopy') or (Cmd='vcenter') or (Cmd='vrule') or
      (Cmd='hrule') or (Cmd='aftergroup') or (Cmd='afterassignment') then Exit(False);
  end;
end;
function TeXLineEnd(const Source:string; Position,Limit:SizeInt):SizeInt;
begin
  Result:=Max(1,Position);
  if Limit>Length(Source) then Limit:=Length(Source);
  while (Result<=Limit) and not (Source[Result] in [#10,#13]) do Inc(Result);
end;
procedure SkipTeXSpace(const S: string; var P: Integer);
begin
  while P<=Length(S) do
    if S[P] in [' ',#9,#10,#13] then Inc(P)
    else if S[P]='%' then
      P:=TeXLineEnd(S,P)
    else Break;
end;
function StripTeXComments(const S:string):string;
var A,P,N:Integer;
  procedure Keep(Count:Integer);
  begin
    if Count<=0 then Exit;
    Move(S[A],Result[N+1],Count); Inc(N,Count);
  end;
begin
  if Pos('%',S)=0 then Exit(S);
  SetLength(Result,Length(S)); A:=1; P:=1; N:=0;
  while P<=Length(S) do case S[P] of
    '\':if not SkipTeXLiteral(S,P) then Inc(P,2);
    '%':begin Keep(P-A); SkipTeXSpace(S,P); A:=P; end;
    else Inc(P);
  end;
  Keep(Length(S)+1-A); SetLength(Result,N);
end;
function ReadTeXCommand(const S: string; var P: Integer): string;
var A:Integer;
begin
  Result:=''; if (P<1) or (P>Length(S)) or (S[P]<>'\') then Exit;
  Inc(P); A:=P;
  if (P<=Length(S)) and (S[P] in ['a'..'z','A'..'Z','@']) then
    while (P<=Length(S)) and (S[P] in ['a'..'z','A'..'Z','@']) do Inc(P)
  else if P<=Length(S) then begin
    Inc(P);
    while (P<=Length(S)) and (Byte(S[P]) and $C0=$80) do Inc(P);
  end;
  Result:=Copy(S,A,P-A);
end;
function EndsTeXControlWord(const Text:string; Offset:SizeInt):Boolean;
var Q,Slashes:SizeInt;
begin
  Q:=Min(Offset,Length(Text)); Result:=False;
  if (Q<=0) or not (Text[Q] in ['a'..'z','A'..'Z','@']) then Exit;
  while (Q>0) and (Text[Q] in ['a'..'z','A'..'Z','@']) do Dec(Q);
  Slashes:=0; while (Q>0) and (Text[Q]='\') do begin Inc(Slashes); Dec(Q); end;
  Result:=Odd(Slashes);
end;
function SubstituteTeXParameters(const Template:string; const Arguments:array of string;
  out Expanded:string; Limit:Integer; TestValues:PTeXArgumentValues; SeparateEnd:Boolean):Boolean;
var P,A,Count,Index,Total,Destination,Pass,Separator,I:SizeInt;
    WordEnd,TrailingWord:Boolean; ArgumentWordEnd:array[0..8] of Boolean;
    Argument:PAnsiString; TestAfter:Integer;
  procedure Segment;
  begin
    A:=P; Index:=-1; WordEnd:=False;
    case Template[P] of
      '\':begin
        Inc(P);
        if (P<=Length(Template)) and (Template[P] in ['a'..'z','A'..'Z','@']) then begin
          while (P<=Length(Template)) and (Template[P] in ['a'..'z','A'..'Z','@']) do Inc(P);
          if (TestValues<>nil) and (A>=TestAfter) and (Template[A+1] in ['I','i','@','n']) then
            TestAfter:=ConditionalTestEnd(Template,Copy(Template,A+1,P-A-1),P);
          WordEnd:=True;
        end
        else if P<=Length(Template) then Inc(P);
      end;
      '%':P:=TeXLineEnd(Template,P);
      '#':begin
        if (P<Length(Template)) and (Template[P+1]='#') then begin Inc(P); A:=P; Inc(P); end
        else if (P<Length(Template)) and (Template[P+1] in ['1'..'9']) and
          (Ord(Template[P+1])-Ord('1')<Length(Arguments)) then begin
          Index:=Ord(Template[P+1])-Ord('1'); Inc(P,2);
        end else Inc(P);
      end;
      else begin
        Inc(P); while (P<=Length(Template)) and not (Template[P] in ['\','%','#']) do Inc(P);
      end;
    end;
    Count:=P-A; Separator:=0;
    if Index>=0 then begin
      if A<TestAfter then begin
        Argument:=@TestValues^[Index+1]; WordEnd:=EndsTeXControlWord(Argument^);
      end else begin
        Argument:=@Arguments[Index]; WordEnd:=ArgumentWordEnd[Index];
      end;
      Count:=Length(Argument^);
      if (Count>0) and TrailingWord and (Argument^[1] in ['a'..'z','A'..'Z','@']) then Separator:=1;
    end else if TrailingWord and (Template[A] in ['a'..'z','A'..'Z','@']) then Separator:=1;
  end;
begin
  Result:=False; Expanded:=''; if Limit<0 then Exit;
  { TeX substitutes parameter tokens, not text inside control symbols or
    arguments already inserted. Separate joined control words and measure
    first to bound allocation. }
  for I:=0 to High(ArgumentWordEnd) do
    if I<Length(Arguments) then ArgumentWordEnd[I]:=EndsTeXControlWord(Arguments[I]);
  Total:=0; Destination:=1;
  for Pass:=1 to 2 do begin
    P:=1; TestAfter:=0; TrailingWord:=False;
    while P<=Length(Template) do begin
      Segment;
      if Pass=1 then begin
        if Count+Separator>Limit-Total then Exit; Inc(Total,Count+Separator);
      end else if Count>0 then begin
        if Separator>0 then begin Expanded[Destination]:=' '; Inc(Destination); end;
        if Index>=0 then Move(Argument^[1],Expanded[Destination],Count)
        else Move(Template[A],Expanded[Destination],Count);
        Inc(Destination,Count);
      end;
      if Count>0 then TrailingWord:=WordEnd;
    end;
    { A final control word must also remain separate from following source. }
    if TrailingWord and SeparateEnd then
      if Pass=1 then begin if Total=Limit then Exit; Inc(Total); end
      else Expanded[Destination]:=' ';
    if Pass=1 then SetLength(Expanded,Total);
  end;
  Result:=True;
end;
function ReadTeXGroup(const S:string; var P:Integer; OpenChar,CloseChar:Char; Literal:Boolean; Closed:PBoolean; Limit:Integer):string;
var A,D,Braces:Integer;
begin
  Result:=''; SkipTeXSpace(S,P); if Closed<>nil then Closed^:=False;
  if Limit>Length(S) then Limit:=Length(S);
  if P>Limit then begin P:=Limit+1; Exit; end;
  if S[P]<>OpenChar then Exit;
  Inc(P); A:=P; D:=1; Braces:=0;
  while P<=Limit do
  begin
    if S[P]='\' then begin Inc(P); if P<=Limit then Inc(P); Continue; end;
    if (S[P]='%') and not Literal then
    begin P:=TeXLineEnd(S,P,Limit); Continue; end;
    { Braced tokens protect an optional argument's delimiters. }
    if OpenChar<>'{' then begin
      if S[P]='{' then Inc(Braces)
      else if (S[P]='}') and (Braces>0) then Dec(Braces);
    end;
    if Braces=0 then
      if S[P]=OpenChar then Inc(D)
      else if S[P]=CloseChar then Dec(D);
    if D=0 then begin
      Result:=Copy(S,A,P-A); Inc(P);
      if Closed<>nil then Closed^:=True;
      Exit;
    end;
    Inc(P);
  end;
  Result:=Copy(S,A,P-A);
end;
function ReadTeXArgument(const Source:string; var Position:Integer; Literal:Boolean):string;
var First:Integer;
begin
  SkipTeXSpace(Source,Position); Result:=''; if Position>Length(Source) then Exit;
  if Source[Position]='{' then Exit(ReadTeXGroup(Source,Position,'{','}',Literal));
  if Source[Position]='\' then Exit('\'+ReadTeXCommand(Source,Position));
  First:=Position; Inc(Position);
  while (Position<=Length(Source)) and (Byte(Source[Position]) and $C0=$80) do Inc(Position);
  Result:=Copy(Source,First,Position-First);
end;
function BibResource(const Command:string):Boolean; inline;
begin Result:=(Command='addbibresource') or (Command='addglobalbib') or (Command='addsectionbib'); end;
function SkipTeXBibResource(const S:string; var P:Integer):Boolean;
var Q:Integer; Command:string;
begin
  Result:=False; Q:=P; Command:=ReadTeXCommand(S,Q);
  if not BibResource(Command) then Exit;
  SkipTeXSpace(S,Q); if Copy(S,Q,1)='[' then ReadTeXGroup(S,Q,'[',']');
  { biblatex changes catcodes for resource names: percent is literal. }
  ReadTeXGroup(S,Q,'{','}',True); P:=Q; Result:=True;
end;
function IsPrimitiveDefinition(const Command:string):Boolean;
begin Result:=(Command='def') or (Command='gdef') or (Command='edef') or (Command='xdef'); end;
function DefinitionModifier(const Command:string):Boolean; inline;
begin Result:=(Command='global') or (Command='long') or (Command='outer') or (Command='protected'); end;
function ReadDefinitionModifiers(const Source:string; var Position:Integer;
  out GlobalDefinition,ProtectExpansion:Boolean):string;
var After,Probe:Integer; Command:string;
begin
  Result:=ReadTeXCommand(Source,Position);
  GlobalDefinition:=(Result='gdef') or (Result='xdef');
  ProtectExpansion:=False;
  Command:=Result; After:=Position;
  while DefinitionModifier(Command) do begin
    GlobalDefinition:=GlobalDefinition or (Command='global');
    ProtectExpansion:=ProtectExpansion or (Command='protected');
    SkipTeXSpace(Source,After); Command:=ReadTeXCommand(Source,After);
  end;
  if Command='expandafter' then begin
    SkipTeXSpace(Source,After); Command:=ReadTeXCommand(Source,After);
    if not IsCommandDeclaration(Command) and (Command<>'let') then Exit;
    Probe:=After; SkipTeXSpace(Source,Probe);
    if ReadTeXCommand(Source,Probe)<>'csname' then Exit;
    Result:=Command; Position:=After;
  end;
  if IsPrimitiveDefinition(Command) or (Command='let') then begin
    Result:=Command; Position:=After;
    GlobalDefinition:=GlobalDefinition or (Command='gdef') or (Command='xdef');
  end else begin GlobalDefinition:=False; ProtectExpansion:=False; end;
end;
function ReadTeXDefinitionCommand(const Source:string; var Position:Integer; out GlobalDefinition:Boolean):string;
var ProtectExpansion:Boolean;
begin Result:=ReadDefinitionModifiers(Source,Position,GlobalDefinition,ProtectExpansion); end;

function PairedDeclaration(const Cmd:string):Boolean;
begin
  Result:=(Cmd='DeclarePairedDelimiter') or (Cmd='DeclarePairedDelimiterX') or (Cmd='DeclarePairedDelimiterXPP');
end;

function IsDocumentCommand(const Cmd:string):Boolean;
begin
  case Cmd of
    'NewDocumentCommand','RenewDocumentCommand','DeclareDocumentCommand','ProvideDocumentCommand',
    'NewExpandableDocumentCommand','RenewExpandableDocumentCommand','DeclareExpandableDocumentCommand',
    'ProvideExpandableDocumentCommand':Result:=True;
    else Result:=False;
  end;
end;

function IsCommandDeclaration(const Cmd:string):Boolean;
begin
  case Cmd of
    'def','gdef','edef','xdef','@namedef','newcommand','renewcommand','providecommand',
    'newrobustcmd','renewrobustcmd','providerobustcmd','DeclareRobustCommand','DeclareMathOperator':Result:=True;
    else Result:=IsDocumentCommand(Cmd) or PairedDeclaration(Cmd);
  end;
end;

procedure ReadPairedDeclaration(const Cmd,S:string; var P:Integer; Info:TDelimiterMacro);
var Count:Integer; Before,Left,Right,After,Body:string;
begin
  Count:=1; Before:=''; After:=''; Body:='#1';
  if Cmd<>'DeclarePairedDelimiter' then Count:=StrToIntDef(Trim(ReadTeXGroup(S,P,'[',']')),1);
  if Cmd='DeclarePairedDelimiterXPP' then Before:=ReadTeXArgument(S,P);
  Left:=ReadTeXArgument(S,P); Right:=ReadTeXArgument(S,P);
  if Cmd='DeclarePairedDelimiterXPP' then After:=ReadTeXArgument(S,P);
  if Cmd<>'DeclarePairedDelimiter' then Body:=ReadTeXArgument(S,P);
  if Info=nil then Exit;
  Info.Parts.Prefix:=Before; Info.Parts.Opening:=Left; Info.Parts.Closing:=Right; Info.Parts.Suffix:=After;
  Info.Body:=Body; Info.ProtectExpansion:=True;
  if (Count>=1) and (Count<=9) then Info.SetSignature(StringOfChar('m',Count))
  else Info.ArgCount:=-1;
end;

function IsEnvironmentDeclaration(const Cmd:string):Boolean;
begin
  case Cmd of
    'newenvironment','renewenvironment','provideenvironment','NewDocumentEnvironment',
    'RenewDocumentEnvironment','ProvideDocumentEnvironment','DeclareDocumentEnvironment':Result:=True;
    else Result:=False;
  end;
end;

procedure ReadClassicArguments(const S:string; var P:Integer; Info:TMacroInfo);
var Count:Integer; Default:string;
begin
  SkipTeXSpace(S,P); if Copy(S,P,1)<>'[' then Exit;
  Count:=StrToIntDef(ReadTeXGroup(S,P,'[',']'),0);
  if Info<>nil then Info.ArgCount:=Count;
  SkipTeXSpace(S,P); if Copy(S,P,1)<>'[' then Exit;
  Default:=ReadTeXGroup(S,P,'[',']');
  if Info<>nil then begin Info.OptionalFirst:=True; Info.DefaultArgument:=Default; end;
end;

function ReadEnvironmentParts(const S,Cmd:string; var P:Integer; Info:TEnvironmentMacro):string;
var Spec,Opening,Closing:string; Complete:Boolean; I:Integer;
begin
  if Copy(S,P,1)='*' then Inc(P);
  Result:=ReadTeXGroup(S,P,'{','}');
  if Pos('Document',Cmd)>0 then begin
    Spec:=ReadTeXGroup(S,P,'{','}');
    if Info<>nil then Info.SetSignature(Spec);
  end else ReadClassicArguments(S,P,Info);
  Opening:=ReadTeXGroup(S,P,'{','}'); Closing:=ReadTeXGroup(S,P,'{','}',False,@Complete);
  if Info=nil then Exit;
  Info.Name:=Result; Info.ProtectExpansion:=True; Info.Body:=Opening; Info.Closing:=Closing;
  if not Complete or (Info.ArgCount<0) or (Info.ArgCount>9) then Exit;
  for I:=1 to Info.ArgCount do
    case Info.Parameter(I).Kind of
      'm','o','O','s','t','r','R','d','D','e','E':;
      'b':if I=Info.ArgCount then Info.CapturesBody:=True else Exit;
      else Exit;
    end;
  Info.Expandable:=True;
end;

function ReadDefinedName(const S,Cmd:string; var P:Integer; Registry:TMacroRegistry):string;
var Q:Integer; Raw:string;
begin
  Result:=''; SkipTeXSpace(S,P); if P>Length(S) then Exit;
  if Cmd='@namedef' then begin
    if not ReadIndirectName(S,Cmd,P,Registry,Result) then Result:='';
  end else if S[P]='{' then begin
    Raw:=ReadTeXGroup(S,P,'{','}'); Q:=1; SkipTeXSpace(Raw,Q); Result:=ReadTeXCommand(Raw,Q);
  end else if S[P]='\' then begin
    Result:=ReadTeXCommand(S,P);
    if (Result='csname') and not ReadIndirectName(S,'csname',P,Registry,Result) then Result:='';
  end else Inc(P);
end;

function ReadDefinitionArguments(const S:string; var P:Integer; const Cmd:string):Boolean;
var Q,Count:Integer; Test:string;
begin
  Result:=False; Q:=P;
  if Cmd='hyphenation' then begin ReadTeXGroup(S,P,'{','}'); Exit(P>Q); end;
  if IsEnvironmentDeclaration(Cmd) then begin
    ReadEnvironmentParts(S,Cmd,Q,nil); P:=Q; Exit(True);
  end;
  if Cmd='newif' then begin
    SkipTeXSpace(S,Q); Test:=ReadTeXCommand(S,Q);
    if (Length(Test)>2) and (Copy(Test,1,2)='if') then begin P:=Q; Result:=True; end;
    Exit;
  end;
  if not (IsCommandDeclaration(Cmd) or (Cmd='let') or
    (Cmd='undef') or (Cmd='csundef') or (Cmd='UndefineDocumentCommand')) then Exit;
  if Copy(S,Q,1)='*' then Inc(Q);
  ReadDefinedName(S,Cmd,Q,nil);
  if (Cmd='undef') or (Cmd='csundef') or (Cmd='UndefineDocumentCommand') then begin P:=Q; Exit(True); end;
  if Cmd='let' then begin
    SkipTeXSpace(S,Q); if Copy(S,Q,1)='=' then Inc(Q); ReadDefinedName(S,'',Q,nil);
  end else if IsPrimitiveDefinition(Cmd) or (Cmd='@namedef') then begin
    ReadPrimitiveParameters(S,Q,Count);
    ReadTeXGroup(S,Q,'{','}');
  end else if PairedDeclaration(Cmd) then begin
    ReadPairedDeclaration(Cmd,S,Q,nil);
  end else begin
    if Pos('DocumentCommand',Cmd)>0 then ReadTeXGroup(S,Q,'{','}')
    else begin
      SkipTeXSpace(S,Q);
      while Copy(S,Q,1)='[' do begin ReadTeXGroup(S,Q,'[',']'); SkipTeXSpace(S,Q); end;
    end;
    ReadTeXGroup(S,Q,'{','}');
  end;
  P:=Q; Result:=True;
end;
function ReadTeXDefinition(const S:string; var P:Integer):Boolean;
var Q:Integer; Cmd:string; GlobalDefinition:Boolean;
begin
  Q:=P; Cmd:=ReadTeXDefinitionCommand(S,Q,GlobalDefinition);
  Result:=ReadDefinitionArguments(S,Q,Cmd);
  if Result then P:=Q;
end;
function ReadVisibleCommand(const Source:string; var P:Integer; out Command:string):Boolean;
var A:Integer;
begin
  A:=P; Command:=ReadBodyCommand(Source,P);
  if Length(Command)<=1 then Exit(True);
  if DefinitionModifier(Command) or (Command='expandafter') then begin
    Result:=not ReadTeXDefinition(Source,A); if not Result then P:=A;
  end else Result:=not (ReadDefinitionArguments(Source,P,Command) or SkipLiteralArguments(Source,Command,P));
end;
function NextTeXCommand(const Source:string; var P:Integer; out Command:string; Start:PInteger;
  const ShortVerbs:TSysCharSet):Boolean;
var A:Integer; Tokens:TSysCharSet;
begin
  Tokens:=ShortVerbs+['\','%'];
  while P<=Length(Source) do begin
    while (P<=Length(Source)) and not (Source[P] in Tokens) do Inc(P);
    if P>Length(Source) then Break;
    if Source[P]='%' then begin SkipTeXSpace(Source,P); Continue; end;
    if Source[P]<>'\' then begin if not SkipShortVerb(Source,P) then Inc(P); Continue; end;
    A:=P; if not ReadVisibleCommand(Source,P,Command) then Continue;
    if Start<>nil then Start^:=A;
    Exit(True);
  end;
  Result:=False;
end;
procedure ReadPackageDeclaration(const Source:string; var P:Integer; out Options,Names:string);
begin
  Options:=StripTeXComments(ReadTeXGroup(Source,P,'[',']'));
  Names:=Trim(StripTeXComments(ReadTeXGroup(Source,P,'{','}')));
end;
function IsPackageCommand(const Name:string):Boolean; inline;
begin Result:=(Name='usepackage') or (Name='RequirePackage'); end;
function NextPreambleItem(const Source:string; var P:Integer; out Item:TTeXPreambleItem):Boolean;
var Depth:Integer;
begin
  { Each call starts at the outer level. Only the real document opening
    reaches callers, even when package options or examples contain commands. }
  Depth:=0;
  with Item do while P<=Length(Source) do begin
    case Source[P] of
      '%':begin SkipTeXSpace(Source,P); Continue; end;
      '{':begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
      '\':Start:=P;
      else begin Inc(P); Continue; end;
    end;
    if not ReadVisibleCommand(Source,P,Name) then Continue;
    if Name='newtheorem' then begin
      Complete:=ReadTheoremArguments(Source,P,Theorem);
      if Depth=0 then Exit(True);
      Continue;
    end;
    SkipTeXSpace(Source,P);
    HasOptions:=(P<=Length(Source)) and (Source[P]='['); Options:='';
    if HasOptions then begin
      Options:=ReadTeXGroup(Source,P,'[',']'); SkipTeXSpace(Source,P);
      while (P<=Length(Source)) and (Source[P]='[') do begin
        ReadTeXGroup(Source,P,'[',']'); SkipTeXSpace(Source,P);
      end;
    end;
    Argument:=ReadTeXGroup(Source,P,'{','}',BibResource(Name),@Complete);
    if Name='begin' then begin
      if not Complete then Continue;
      if (Depth=0) and (Argument='document') then Exit(True);
      Inc(Depth);
    end else if Name='end' then begin
      if Complete and (Depth>0) then Dec(Depth);
    end else if Depth=0 then Exit(True);
  end;
  Result:=False;
end;
function ReadTheoremArguments(const S:string; var P:Integer; out Args:TTeXTheoremArguments):Boolean;
var Complete:Boolean;
  function Optional:string;
  var Q:Integer;
  begin
    Result:=''; Q:=P; SkipTeXSpace(S,Q);
    if (Q<=Length(S)) and (S[Q]='[') then begin
      Result:=ReadTeXGroup(S,Q,'[',']',False,@Complete); P:=Q;
    end;
  end;
begin
  SkipTeXSpace(S,P); Args.Starred:=(P<=Length(S)) and (S[P]='*');
  if Args.Starred then Inc(P);
  Args.Name:=ReadTeXGroup(S,P,'{','}',False,@Complete);
  if not Complete or (Args.Name='') then Exit(False);
  Args.Shared:=Optional;
  Args.Title:=ReadTeXGroup(S,P,'{','}',False,@Complete);
  if Complete then Args.Within:=Optional;
  Result:=Complete;
end;
function ReadTeXTheoremDefinition(const S:string; var P:Integer):Boolean;
var Q:Integer; Args:TTeXTheoremArguments;
begin
  Q:=P; Result:=ReadTeXCommand(S,Q)='newtheorem';
  if Result then begin ReadTheoremArguments(S,Q,Args); P:=Q; end;
end;
{$I texintegerstate.inc}
function ContainsTeXDefinitions(const S:string; Registry:TMacroRegistry; Headings:Boolean):Boolean;
var P,Q:Integer; Command:string;
begin
  Result:=False; P:=1;
  while P<=Length(S) do begin
    if S[P]='%' then begin P:=TeXLineEnd(S,P); Continue; end;
    if S[P]<>'\' then begin Inc(P); Continue; end;
    if SkipTeXRegisterOutput(S,P,Registry) or SkipTeXLiteral(S,P) then Continue;
    Q:=P; if ReadTeXDeclaration(S,Q,Registry) then Exit(True);
    Command:=ReadTeXCommand(S,P);
    if Headings and ((SectionIndex(Command)>=0) or SectionControl(Command)) then Exit(True);
  end;
end;
function TeXDefinitionName(const S:string; Registry:TMacroRegistry):string;
var P:Integer; Cmd:string; GlobalDefinition:Boolean;
begin
  P:=1; Cmd:=ReadTeXDefinitionCommand(S,P,GlobalDefinition); if Copy(S,P,1)='*' then Inc(P);
  Result:=ReadDefinedName(S,Cmd,P,Registry);
end;
constructor TMacroInfo.Create;
begin inherited Create; FReferences:=1; end;
{$I texparameters.inc}
procedure TMacroInfo.Retain;
begin Inc(FReferences); end;
procedure TMacroInfo.Release;
begin Dec(FReferences); if FReferences=0 then Free; end;
constructor TMacroRegistry.TDefinitions.Create(Source:TDefinitions);
var I:Integer;
begin
  inherited Create;
  References:=1; CaseSensitive:=True; UseLocale:=False; Sorted:=True;
  if Source=nil then Exit;
  Assign(Source);
  for I:=0 to Count-1 do TMacroInfo(Objects[I]).Retain;
end;
procedure TMacroRegistry.TDefinitions.Release;
var I:Integer;
begin
  Dec(References); if References>0 then Exit;
  for I:=0 to Count-1 do TMacroInfo(Objects[I]).Release;
  Free;
end;
function RegistryList(Separator:Char='='):TStringList;
begin
  Result:=TStringList.Create;
  Result.CaseSensitive:=True; Result.UseLocale:=False; Result.NameValueSeparator:=Separator;
end;
constructor TMacroRegistry.Create;
begin
  FItems:=TDefinitions.Create;
  FLengths:=FontLengths(10,345); FLengths.Lookup:=@LookupQuantity;
  FVisited:=RegistryList; FVisited.CaseSensitive:=FileNameCaseSensitive;
  FImports:=RegistryList(#0); FImportOptions:=RegistryList(#0);
  FTheorems:=RegistryList; FEnvironments:=RegistryList;
  FSymbolFonts:=RegistryList; FSavedBoxes:=RegistryList(#1);
end;
destructor TMacroRegistry.Destroy;
begin
  FImportOptions.Free; FSavedBoxes.Free; FRegisters.Free; FCounterParents.Free;
  if FItems<>nil then FItems.Release;
  FVisited.Free; FImports.Free; FTheorems.Free; FEnvironments.Free; FSymbolFonts.Free; inherited Destroy;
end;
procedure TMacroRegistry.ApplyBody(const Source,Directory:string; HeaderSize:Integer);
var Base:QWord; J:Integer;
begin
  if HeaderSize>=Length(Source) then Exit;
  Base:=FRevision;
  Scan(MaskShortVerbs(Copy(Source,HeaderSize+1,MaxInt),FShortVerbs),Directory,0);
  if FRevision=Base then Exit;
  { Share style keys for identical declarations. Heading counters alone
    leave the header's definitions intact. }
  {$push}{$Q-}{$R-}
  for J:=HeaderSize+1 to Length(Source) do Base:=(Base xor Byte(Source[J]))*QWord(1099511628211);
  {$pop}
  FRevision:=Base;
end;
procedure TMacroRegistry.Load(const Source,Directory,Engine:string);
var I,N,Baseline:Integer; Header,Key,Root:string; Entry:TRegistryCache;
    BeginsDocument:Boolean; Metric:TDisplayMetric;
begin
  N:=TeXHeaderLength(Source); BeginsDocument:=N>0; if not BeginsDocument then N:=Length(Source);
  Header:=Copy(Source,1,N); Root:=IncludeTrailingPathDelimiter(ExpandFileName(Directory));
  Key:=Root+#0+Engine+#0+IntToStr(ExtensionSyntaxRevision)+#0+Header;
  for I:=RegistryCache.Count-1 downto 0 do begin
    Entry:=TRegistryCache(RegistryCache[I]); if Entry.Key<>Key then Continue;
    if CacheValid(Entry) then begin
      Assign(Entry.Registry); FTrackDocumentCounters:=False; ApplyBody(Source,Directory,N); Exit;
    end;
    RegistryCache.Delete(I); Break;
  end;
  if FItems.Count>0 then begin FItems.Release; FItems:=nil; FItems:=TDefinitions.Create; end;
  FVisited.Clear; FImports.Clear; FImportOptions.Clear; FTheorems.Clear; FEnvironments.Clear;
  FSymbolFonts.Clear; FSavedBoxes.Clear; FHyphenation:=nil; FReadBytes:=0;
  FreeAndNil(FRegisters); FreeAndNil(FCounterParents); FHasRegisters:=False; FHasSwitches:=False; FSections:=Default(TSectionState);
  { Save preamble values for document scans, which also track automatic increments in the body. }
  FTrackDocumentCounters:=True;
  FillChar(FDocumentCounters,SizeOf(FDocumentCounters),0);
  FDocumentCounters[DocumentCounterIndex('page')]:=1;
  DefinitionsChanged;
  FSourceDirectory:=Root; FEngine:=Engine; FPresentation:=False; FAMSMath:=False;
  FLeftTags:=False; FFlushMath:=False;
  FShortVerbs:=ShortVerbDelimiters(Header);
  FMathSizes:=nil; FScaledExtension:=False; FClassOptions:=''; FLastHeading:=-1;
  FLengths:=DocumentMeasurements(Header,Engine).Lengths;
  FLengths.Engine:=Engine; FLengths.Lookup:=@LookupQuantity;
  FSymbolFonts.Values['operators']:='cmr10'; FSymbolFonts.Values['letters']:='cmmi10';
  FSymbolFonts.Values['symbols']:='cmsy10'; FSymbolFonts.Values['largesymbols']:='cmex10';
  InstallPackagePreview('latex','latex.ltx');
  Baseline:=FLengths.Values[lmBaseline];
  Scan(Header,Directory,0);
  { The kernel selects normalsize again at the start of the body. }
  if BeginsDocument and (FRegisters<>nil) then begin
    FLengths.Values[lmBaseline]:=Baseline; FRegisters.Values['baselineskip']:='';
    for Metric:=lmAboveDisplay to lmBelowShort do
      if Metric in FLengths.Modified then FRegisters.Values[DisplaySkipNames[Metric]]:='';
    FLengths.Modified:=FLengths.Modified-[lmBaseline,lmAboveDisplay..lmBelowShort];
  end;
  if Length(Header)<=65536 then begin
    Entry:=TRegistryCache.Create; Entry.Key:=Key; Entry.Registry:=Clone; Entry.Stamps:=TStringList.Create;
    for I:=0 to FImports.Count-1 do Entry.Stamps.Add(SourceStamp(FImports.ValueFromIndex[I],Root));
    if RegistryCache.Count>=4 then RegistryCache.Delete(0); RegistryCache.Add(Entry);
  end;
  FTrackDocumentCounters:=False; ApplyBody(Source,Directory,N);
end;
function TMacroRegistry.Clone:TMacroRegistry;
begin
  Result:=TMacroRegistry.Create; Result.Assign(Self);
end;
procedure TMacroRegistry.Assign(Other:TMacroRegistry);
begin
  if Other=Self then Exit;
  AssignDefinitions(Other);
  FVisited.Assign(Other.FVisited); FImports.Assign(Other.FImports); FImportOptions.Assign(Other.FImportOptions);
  FReadBytes:=Other.FReadBytes; FSourceDirectory:=Other.FSourceDirectory; FEngine:=Other.FEngine;
  FPresentation:=Other.FPresentation; FClassOptions:=Other.FClassOptions; FLastHeading:=Other.FLastHeading;
  FScaledExtension:=Other.FScaledExtension; FAMSMath:=Other.FAMSMath;
  FLeftTags:=Other.FLeftTags; FFlushMath:=Other.FFlushMath;
  FShortVerbs:=Other.FShortVerbs;
end;
procedure TMacroRegistry.AssignDefinitions(Other:TMacroRegistry);
  procedure AssignList(var Dest:TStringList; Source:TStringList);
  begin
    if Source=nil then FreeAndNil(Dest)
    else begin
      if Dest=nil then begin Dest:=TStringList.Create; Dest.CaseSensitive:=True; end;
      Dest.Assign(Source);
    end;
  end;
begin
  { Counters change in most paragraphs. Share the sorted command index
    until a scope actually adds or replaces a definition. }
  Inc(Other.FItems.References); FItems.Release; FItems:=Other.FItems;
  FTheorems.Assign(Other.FTheorems); FEnvironments.Assign(Other.FEnvironments);
  FSymbolFonts.Assign(Other.FSymbolFonts);
  FSavedBoxes.Assign(Other.FSavedBoxes);
  AssignList(FRegisters,Other.FRegisters); AssignList(FCounterParents,Other.FCounterParents);
  FMathSizes:=Other.FMathSizes; FHyphenation:=Other.FHyphenation;
  FLengths:=Other.FLengths; FLengths.Lookup:=@LookupQuantity;
  FHasRegisters:=Other.FHasRegisters; FHasSwitches:=Other.FHasSwitches; FSections:=Other.FSections;
  FTrackDocumentCounters:=Other.FTrackDocumentCounters; FDocumentCounters:=Other.FDocumentCounters;
  FRevision:=Other.FRevision;
end;
procedure TMacroRegistry.ApplyDefinitions(const Source:string);
begin Scan(Source,FSourceDirectory,0); end;
procedure TMacroRegistry.DefinitionsChanged;
begin Inc(RegistryRevision); FRevision:=RegistryRevision; end;
procedure TMacroRegistry.Store(Info:TMacroInfo; BuiltIn:Boolean);
var I:Integer; Shared:TDefinitions;
begin
  I:=FItems.IndexOf(Info.Name);
  if (I>=0) and (FItems.Objects[I]=Info) then Exit;
  if (I<0) and (FItems.Count>=4096) and not BuiltIn then Exit;
  if FItems.References>1 then begin
    Shared:=FItems; FItems:=TDefinitions.Create(Shared); Shared.Release;
  end;
  if I>=0 then begin
    Info.Retain; TMacroInfo(FItems.Objects[I]).Release; FItems.Objects[I]:=Info;
  end else begin
    FItems.AddObject(Info.Name,Info); Info.Retain;
  end;
  FHasRegisters:=FHasRegisters or Info.IsRegister;
  FHasSwitches:=FHasSwitches or (Info.PreviewAdapter='condition') or (Info.PreviewAdapter='switch');
  DefinitionsChanged;
end;
procedure TMacroRegistry.ApplyDefinition(const Source:string; Scopes:TList);
var P,I:Integer; GlobalDefinition:Boolean; Scope:TMacroRegistry; Info:TMacroInfo; Before:QWord;
    Assignment:TTeXRegisterAssignment;
begin
  P:=1;
  if ApplySwitch(Source,P,Scopes) then Exit;
  if ReadTeXRegisterAssignment(Source,P,Assignment,Self) then begin ApplyRegister(Assignment,Scopes); Exit; end;
  Before:=FRevision; ApplyDefinitions(Source);
  if (Scopes=nil) or (Before=FRevision) then Exit;
  P:=1; ReadTeXDefinitionCommand(Source,P,GlobalDefinition);
  if not GlobalDefinition then Exit;
  Info:=Find(TeXDefinitionName(Source,Self)); if Info=nil then Exit;
  { Global assignments retain the replacement resolved in the inner scope. }
  for I:=0 to Scopes.Count-1 do begin
    Scope:=TMacroRegistry(Scopes[I]);
    if (Scope<>nil) and (Scope<>Self) then Scope.Store(Info);
  end;
end;
function TMacroRegistry.ProjectSource(const Path:string):Boolean;
begin
  Result:=(Path='') or ((FSourceDirectory<>'') and StartsStr(FSourceDirectory,Path));
end;
{$I texexpansion.inc}
function TMacroRegistry.SavedBox(const Name:string):string;
begin Result:=FSavedBoxes.Values[Trim(Name)]; end;
function TMacroRegistry.FreezeBox(const Value:string; Depth:Integer):string;
var P,Q,A:Integer; Command,Body,Expanded,Modifier:string; Info:TMacroInfo; Local:TMacroRegistry;
    Arguments:TTeXArgumentValues;
begin
  Result:=Value; if (Depth>=16) or (Length(Value)>65536) then Exit;
  Result:=''; P:=1;
  while P<=Length(Value) do begin
    A:=P;
    if Value[P]='%' then begin
      P:=TeXLineEnd(Value,P);
      Result:=Result+Copy(Value,A,P-A); Continue;
    end;
    if Value[P]='{' then begin
      Body:=ReadTeXGroup(Value,P,'{','}'); Result:=Result+'{'+FreezeBox(Body,Depth+1)+'}'; Continue;
    end;
    if Value[P]<>'\' then begin Result:=Result+Value[P]; Inc(P); Continue; end;
    Q:=P;
    if ReadTeXDefinition(Value,Q) then begin
      Local:=Clone;
      try
        Local.ApplyDefinitions(Copy(Value,P,Q-P));
        Result:=Result+Copy(Value,P,Q-P)+Local.FreezeBox(Copy(Value,Q,MaxInt),Depth+1);
      finally Local.Free; end;
      Exit;
    end;
    Command:=ReadTeXCommand(Value,P);
    if Command='usebox' then begin Result:=Result+SavedBox(ReadTeXArgument(Value,P)); Continue; end;
    Info:=Find(Command);
    if (Info=nil) or not Info.Expandable or Info.Undefined or (Info.PackageSource<>'') or
       (Info.PreviewName<>'') or (Info.ArgCount>9) then begin
      Result:=Result+Copy(Value,A,P-A); Continue;
    end;
    Modifier:='';
    if Info is TDelimiterMacro then Modifier:=TDelimiterMacro(Info).ReadModifier(Value,P,Length(Value));
    Body:=ReplacementBody(Info,Modifier);
    if Body='' then begin Result:=Result+Copy(Value,A,P-A); Continue; end;
    if not Info.ReadArguments(Value,P,Arguments) or
       not SubstituteTeXParameters(Body,Slice(Arguments,Info.ArgCount),Expanded) then Exit(Value);
    Result:=Result+FreezeBox(Expanded,Depth+1);
    if Length(Result)>65536 then Exit(Value);
  end;
end;
procedure TMacroRegistry.InstallPackagePreview(const Name,Path:string);
var Specs,Parts:TStringList; I:Integer; Info:TMacroInfo; Options,Symbol:string;
    Signatures:TSignatureCache; Family,LargeFamily:string; Slot,LargeSlot:Integer;
    Only,Heavy:Boolean;
  procedure CoreGlyph(const Command,Alias:string);
  var M:TMacroInfo;
  begin
    if not TeXSymbol(Command,Family,Slot) then Exit;
    M:=TMacroInfo.Create; M.Name:=Alias; M.PackageSource:=Name; M.Expandable:=True;
    M.GlyphFont:=Family+'10'; M.GlyphCode:=Slot; M.SymbolClass:=TeXSymbolClass(Command);
    if TeXDelimiter(Command,Family,LargeFamily,Slot,LargeSlot) then begin
      M.DelimiterFont:=LargeFamily+'10'; M.DelimiterCode:=LargeSlot;
    end;
    Store(M,True); M.Release;
  end;
  procedure StMaryCommands;
    procedure Composite(const Command,Component,Body,Kind:string);
    var M:TMacroInfo;
    begin
      if Only and (Pos(','+Command+',',Options)=0) then Exit;
      if Only and (Component<>'') then Options:=Options+Component+',';
      M:=TMacroInfo.Create; M.Name:=Command; M.PackageSource:=Name; M.Expandable:=True;
      M.Body:=Body; M.SymbolClass:=Kind; Store(M,True); M.Release;
    end;
  var Base:string;
  begin
    Only:=Pos(',only,',Options)>0; Heavy:=Pos(',heavycircles,',Options)>0;
    Composite('Mapsto','Mapstochar','\Mapstochar\Rightarrow','\mathrel');
    Composite('mapsfrom','mapsfromchar','\leftarrow\mapsfromchar','\mathrel');
    Composite('Mapsfrom','Mapsfromchar','\Leftarrow\Mapsfromchar','\mathrel');
    Composite('Longmapsto','Mapstochar','\Mapstochar\Longrightarrow','\mathrel');
    Composite('longmapsfrom','mapsfromchar','\longleftarrow\mapsfromchar','\mathrel');
    Composite('Longmapsfrom','Mapsfromchar','\Longleftarrow\Mapsfromchar','\mathrel');
    Composite('longarrownot','arrownot','\mkern5.5mu\arrownot\mkern-5.5mu','\mathrel');
    Composite('Longarrownot','Arrownot','\mkern5.5mu\Arrownot\mkern-5.5mu','\mathrel');
    if Heavy then begin
      for Base in TStringArray.Create('otimes','odot','oslash','oplus','ominus','bigcirc') do
        CoreGlyph('\'+Base,'var'+Base);
      Options:=Options+'varotimes,varoast,varobar,varodot,varoslash,varobslash,varocircle,varoplus,varominus,varbigcirc,';
    end;
    if not Only or (Pos(',oast,',Options)>0) then CoreGlyph('\circledast',IfThen(Heavy,'varoast','oast'));
    if not Only or (Pos(',ocircle,',Options)>0) then CoreGlyph('\circledcirc',IfThen(Heavy,'varocircle','ocircle'));
    Composite('varcopyright','varbigcirc','\text{©}','\mathord');
  end;
begin
  Specs:=TStringList.Create; Parts:=TStringList.Create;
  try
    Parts.StrictDelimiter:=True; Parts.Delimiter:=#9;
    if (Name='longtable.sty') and (Find('LTcapwidth')=nil) then
      ApplyDefinitions('\newskip\LTpre\newskip\LTpost\newskip\LTleft\newskip\LTright\newdimen\LTcapwidth'+
        '\LTpre=12pt plus4pt minus4pt \LTpost=\LTpre \LTleft=0pt plus 1fill \LTright=\LTleft \LTcapwidth=4in');
    if (Path='') and ((Name='amsfonts.sty') or (Name='amssymb.sty') or (Name='amsmath.sty')) then begin
      TeXCoreSymbolNames(Specs,Name);
      for Symbol in Specs do
        if Find(Copy(Symbol,2,MaxInt))=nil then CoreGlyph(Symbol,Copy(Symbol,2,MaxInt));
    end;
    if (Path='') and ((Name='wasysym.sty') or (Name='stmaryrd.sty')) then begin
      if not LoadBundledText(ChangeFileExt(Name,'.tsv'),Specs) then Exit;
      Only:=False; Heavy:=False;
      Options:=','+FImportOptions.Values[Name]+',';
      if Name='stmaryrd.sty' then StMaryCommands;
      for I:=0 to Specs.Count-1 do begin
        Parts.DelimitedText:=Specs[I]; if not (Parts.Count in [6,8]) then Continue;
        Symbol:=Parts[0];
        if Only and (Pos(','+Symbol+',',Options)=0) then Continue;
        if Heavy then case Symbol of
          'varotimes','varolessthan','varogreaterthan','varovee','varowedge','varoast','varobar','varodot',
          'varoslash','varobslash','varocircle','varoplus','varominus','varbigcirc':Delete(Symbol,1,3);
          'olessthan','ogreaterthan','ovee','owedge','obar','obslash':Symbol:='var'+Symbol;
        end;
        case Symbol of
          'euro':if Pos(',noeuro,',Options)>0 then Continue;
          'varint','varoint','iint','iiint','oiint':
            if (Pos(',nointegrals,',Options)>0) or (Pos(',integrals,',Options)>0) then Continue;
        end;
        Info:=TMacroInfo.Create; Info.Name:=Symbol; Info.PackageSource:=Name; Info.Expandable:=True;
        Info.GlyphFont:=Parts[1]; Info.GlyphCode:=StrToIntDef(Parts[2],0); Info.SymbolClass:=Parts[3];
        Info.GlyphPlan:=Parts[4]; Info.MathGlyphPlan:=Parts[5];
        if Parts.Count=8 then begin
          Info.DelimiterFont:=Parts[6]; Info.DelimiterCode:=StrToIntDef(Parts[7],0);
        end;
        Store(Info,True); Info.Release;
      end;
      Exit;
    end;
    PackagePreviewCommands(ChangeFileExt(ExtractFileName(Name),''),Specs);
    for I:=0 to Specs.Count-1 do begin
      Parts.DelimitedText:=Specs[I]; if Parts.Count<>4 then Continue;
      Info:=TMacroInfo.Create; Info.Name:=Parts[0]; AssignSignature(Info,Parts[1],Signatures);
      Info.Body:=Parts[2]; Info.PreviewAdapter:=Parts[3]; Info.PackageSource:=Path; Info.Expandable:=True;
      Info.PreviewName:=Info.Name;
      Store(Info,True); Info.Release;
    end;
  finally Parts.Free; Specs.Free; end;
end;
function CompactOptions(const Options:string):string;
var P,N:Integer;
begin
  P:=1; N:=0; SetLength(Result,Length(Options));
  while P<=Length(Options) do begin
    SkipTeXSpace(Options,P); if P>Length(Options) then Break;
    if (Options[P]='\') and (P<Length(Options)) then begin Inc(N); Result[N]:='\'; Inc(P); end;
    Inc(N); Result[N]:=Options[P]; Inc(P);
  end;
  SetLength(Result,N);
end;
procedure TMacroRegistry.AddImportOptions(const Name,Options:string);
var Previous,Extra:string;
begin
  if Options='' then Exit;
  Extra:=CompactOptions(Options); if Extra='' then Exit;
  Previous:=FImportOptions.Values[Name];
  if Previous<>'' then Extra:=Previous+','+Extra;
  FImportOptions.Values[Name]:=Extra;
end;
function TMacroRegistry.HasOptions(const Name,Requested:string):Boolean;
var Available,Options,Item:string; P:Integer;
begin
  Available:=FImportOptions.Values[Name]; Options:=CompactOptions(Requested); P:=1;
  while P<=Length(Options) do begin
    Item:=NextTeXListItem(Options,P);
    if (Item<>'') and not TeXListContains(Available,Item) then Exit(False);
  end;
  Result:=True;
end;
function TMacroRegistry.HasImport(const FileName:string):Boolean;
var I:Integer; Suffix:string;
begin
  Suffix:='|'+FileName;
  for I:=0 to FImports.Count-1 do if EndsStr(Suffix,FImports.Names[I]) then Exit(True);
  Result:=False;
end;
function TMacroRegistry.Find(const Name:string):TMacroInfo;
var I,P:Integer; Base,Cmd:string;
begin
  I:=FItems.IndexOf(Name); if I>=0 then Exit(TMacroInfo(FItems.Objects[I]));
  Result:=nil;
  if (Length(Name)>8) and (Name[1] in ['c','@']) then begin
    if StartsStr('csname',Name) then Cmd:='csname'
    else if StartsStr('@nameuse',Name) then Cmd:='@nameuse' else Cmd:='';
    if (Cmd<>'') and not (Name[Length(Cmd)+1] in ['a'..'z','A'..'Z','@']) then begin
      P:=Length(Cmd)+1;
      if ReadIndirectName(Name,Cmd,P,Self,Base) and (P>Length(Name)) then begin
        I:=FItems.IndexOf(Base); if I>=0 then Exit(TMacroInfo(FItems.Objects[I]));
      end;
    end;
  end;
  if (Name<>'') and (Name[Length(Name)]='*') then begin
    Base:=Copy(Name,1,Length(Name)-1); I:=FItems.IndexOf(Base);
    if (I>=0) and (TMacroInfo(FItems.Objects[I]).PreviewAdapter='derivative') then Result:=TMacroInfo(FItems.Objects[I]);
  end;
end;
function TEnvironmentMacro.HeaderCount:Integer;
begin Result:=ArgCount-Ord(CapturesBody); end;

procedure TMacroRegistry.HeadingNames(Dest:TStrings);
var Heading:string;
begin
  Dest.Clear;
  for Heading in SectionNames do if IsDefined(Heading) then Dest.Add(Heading);
end;
function TMacroRegistry.FindEnvironment(const Name:string):TEnvironmentMacro;
var Info:TMacroInfo;
begin
  Result:=nil; if FEnvironments.Count=0 then Exit;
  Info:=Find(Name);
  if (Info is TEnvironmentMacro) and Info.Expandable then Result:=TEnvironmentMacro(Info);
end;

function TMacroRegistry.RequiresLiteralArguments(const Name:string):Boolean;
var Budget:Integer;
  function UsesNative(const Name:string; Depth:Integer):Boolean;
  var Info:TMacroInfo; P:Integer; Command:string;
  begin
    Result:=False; if (Depth>12) or (Budget<=0) then Exit; Dec(Budget);
    Info:=Find(Name); if Info=nil then Exit;
    if Info.PreviewName<>'' then Exit(True);
    if not Info.Expandable or Info.Undefined or (Length(Info.Body)>65536) then Exit;
    P:=1;
    while NextTeXCommand(Info.Body,P,Command) do
      if (Command<>Name) and UsesNative(Command,Depth+1) then Exit(True);
  end;
begin Budget:=64; Result:=UsesNative(Name,0); end;
function TMacroRegistry.IsTheorem(const Name:string):Boolean;
begin Result:=(FTheorems.IndexOf(Name)>=0) or (FPresentation and (BeamerTheoremStyle(Name)<>'')); end;
procedure TMacroRegistry.EnvironmentNames(Dest:TStrings);
var Name:string;
begin
  Dest.AddStrings(FTheorems); Dest.AddStrings(FEnvironments);
  if FPresentation then for Name in TStringArray.Create('frame','columns','column','block','alertblock','exampleblock',
    'overlayarea','overprint','onlyenv','uncoverenv','visibleenv','invisibleenv','actionenv',
    'theorem','corollary','fact','lemma','problem','solution','definition','example','proof') do
    if Dest.IndexOf(Name)<0 then Dest.Add(Name);
  for Name in FItems do
    if (Copy(Name,1,3)='end') and (Length(Name)>3) and (Find(Copy(Name,4,MaxInt))<>nil) and
      (Pos('@',Name)=0) and (Pos(':',Name)=0) then Dest.Add(Copy(Name,4,MaxInt));
end;
procedure TMacroRegistry.Names(Dest:TStrings; ProjectOnly:Boolean);
var I:Integer; Info:TMacroInfo;
begin
  Dest.Clear;
  for I:=0 to FItems.Count-1 do begin
    Info:=TMacroInfo(FItems.Objects[I]);
    if Info is TEnvironmentMacro then Continue;
    if ProjectOnly and (Info.Undefined or Info.IsRegister or not ProjectSource(Info.PackageSource) or
       (Pos('@',Info.Name)>0) or (Info.PreviewAdapter<>'')) then Continue;
    Dest.Add('\'+FItems[I]);
  end;
end;
procedure TMacroRegistry.Scan(const Input,Directory:string; Depth:Integer; const PackagePath:string; Scopes:TObjectList; const Folders:TStringArray);
var P,A,Q,I,N,Count:Integer; Cmd,Name,Value,Path,Spec,Imported,Font,Family,Slot,Parameters,Encoding,ImportName:string;
    M,Target:TMacroInfo; PackageFile,InputFile,Delimiters,NativeAlias,OperatorStar,GlobalDefinition,ProtectExpansion,Chapters:Boolean;
    PackageOptions,Conditional:string; Unclosed:TUnclosedTests;
    TheoremArgs:TTeXTheoremArguments; FontDeclaration:TDocumentFont; Source:string; OwnScopes,ClassSource,LocalSource:Boolean; Assignment:TTeXRegisterAssignment;
    Handlers:TStringList; Signatures:TSignatureCache; InputSpec:TTeXInputSpec; Search,Nested:TStringArray;
  procedure PackageOption;
  var Starred:Boolean; Option,Body,Explicit,InheritedOptions:string; J:Integer;
    procedure Run(const Key:string; Fallback,Once:Boolean);
    var Index:Integer; Code:string;
    begin
      if Key='' then Exit;
      Index:=Handlers.IndexOfName(Key);
      if Index>=0 then begin
        Code:=Handlers.ValueFromIndex[Index];
        if Once then Handlers[Index]:=Key+#0;
      end else if Fallback then Code:=Handlers.Values['*'] else Exit;
      if Code<>'' then Scan('\def\CurrentOption{'+Key+'}'+Code+LineEnding+
        '\def\CurrentOption{}',Directory,Depth+1,PackagePath,Scopes);
    end;
    procedure RunList(const Options:string; Fallback,Once:Boolean);
    var At:Integer;
    begin
      At:=1;
      while At<=Length(Options) do Run(NextTeXListItem(Options,At),Fallback,Once);
    end;
  begin
    SkipTeXSpace(Source,P);
    Starred:=(P<=Length(Source)) and (Source[P]='*'); if Starred then Inc(P);
    if Cmd='DeclareOption' then begin
      if Starred then Option:='*' else Option:=CompactOptions(ReadTeXGroup(Source,P,'{','}'));
      Body:=ReadTeXGroup(Source,P,'{','}');
      if Handlers=nil then Handlers:=RegistryList(#0);
      if Option<>'' then Handlers.Values[Option]:=Body;
      Exit;
    end;
    if Cmd='ExecuteOptions' then begin
      Explicit:=CompactOptions(ReadTeXGroup(Source,P,'{','}'));
      if Handlers<>nil then RunList(Explicit,False,False);
      Exit;
    end;
    if Handlers=nil then Exit;
    Explicit:=FImportOptions.Values[ExtractFileName(PackagePath)];
    if ClassSource then InheritedOptions:='' else InheritedOptions:=FClassOptions;
    { Standard processing follows declaration order. The starred form
      reads class options first, then the package's explicit list. }
    if Starred then RunList(InheritedOptions,False,True)
    else for J:=0 to Handlers.Count-1 do begin
      Option:=Handlers.Names[J];
      if TeXListContains(InheritedOptions,Option) or TeXListContains(Explicit,Option) then Run(Option,False,True);
    end;
    RunList(Explicit,True,False);
    FreeAndNil(Handlers);
  end;
  function Token:string;
  begin
    SkipTeXSpace(Source,P);
    if Copy(Source,P,1)='{' then Exit(ReadTeXGroup(Source,P,'{','}'));
    if Copy(Source,P,1)='\' then Exit('\'+ReadTeXCommand(Source,P));
    Result:=Copy(Source,P,1); if Result<>'' then Inc(P);
  end;
  procedure StoreMacro;
  var TokenSource,NativeFamily,NativeCommand,Encoding:string; TokenPos,NativeCode,ScopeIndex:Integer;
  begin
    M.PackageSource:=PackagePath;
    M.Expandable:=not (M.Undefined or M.IsRegister) and
      ((PackagePath='') or (not M.DelimitedArguments and SimplePackageBody(M.Body)));
    if (M.ArgCount<0) or (M.ArgCount>9) then begin M.ArgCount:=0; M.Expandable:=False; end;
    if (PackagePath<>'') and (Pos('@',Name)>0) and (M.GlyphFont='') then begin M.Free; Exit; end;
    if (PackagePath<>'') and (M.ArgCount<=9) then begin
      if (M.ArgCount>0) and (Pos('\char',M.Body)>0) then begin
        FSymbolFonts.Values['@'+Name]:=M.Body; FSymbolFonts.Values['?'+Name]:=IntToStr(M.ArgCount);
      end;
      TokenPos:=Pos('\fontencoding',M.Body);
      if TokenPos>0 then begin
        ReadTeXCommand(M.Body,TokenPos); Encoding:=ReadTeXGroup(M.Body,TokenPos,'{','}');
        TokenPos:=Pos('\fontfamily',M.Body);
        if TokenPos>0 then begin
          ReadTeXCommand(M.Body,TokenPos); NativeFamily:=ReadTeXGroup(M.Body,TokenPos,'{','}');
          if (M.ArgCount=1) and (NativeFamily='#1') then FSymbolFonts.Values['@font:'+Name]:=Encoding
          else if NativeFamily<>'' then FSymbolFonts.Values[Name]:=TeXPackageFont(Encoding,NativeFamily,Directory);
        end;
      end;
      TokenSource:=Trim(M.Body); TokenPos:=1; NativeCommand:=ReadTeXCommand(TokenSource,TokenPos);
      if (M.ArgCount=0) and ((Pos('\char',M.Body)>0) or (Pos('\hbox',M.Body)>0) or
        (Pos('\wasy@over',M.Body)>0) or (FSymbolFonts.Values['@'+NativeCommand]<>'')) then begin
        FontSymbolRun(M.Body,FSymbolFonts,M.GlyphPlan);
        FontSymbolRun(M.Body,FSymbolFonts,M.MathGlyphPlan,True);
        if M.MathGlyphPlan=M.GlyphPlan then M.MathGlyphPlan:='';
      end;
      if M.GlyphPlan<>'' then begin
        FSymbolFonts.Values['#'+Name]:=M.GlyphPlan;
        FSymbolFonts.Values['#math:'+Name]:=M.MathGlyphPlan;
      end;
    end;
    if not M.Undefined and (M.ArgCount=0) and (M.Body<>'') then begin
      TokenSource:=Trim(M.Body); TokenPos:=1; NativeCommand:=ReadTeXCommand(TokenSource,TokenPos);
      if (TokenPos>Length(TokenSource)) and TeXSymbol('\'+NativeCommand,NativeFamily,NativeCode) then begin
        M.NativeName:='\'+NativeCommand; M.SymbolClass:=TeXSymbolClass(M.NativeName);
      end;
    end;
    I:=FItems.IndexOf(Name);
    if (Cmd='providecommand') or (Cmd='providerobustcmd') or (Cmd='ProvideDocumentCommand') or
       (Cmd='ProvideExpandableDocumentCommand') then
      if (I>=0) and not TMacroInfo(FItems.Objects[I]).Undefined then begin M.Free; Exit; end;
    Store(M);
    if GlobalDefinition and (Scopes<>nil) and (Find(Name)=M) then
      for ScopeIndex:=0 to Scopes.Count-1 do TMacroRegistry(Scopes[ScopeIndex]).Store(M);
    M.Release;
  end;
begin
  if Depth>12 then Exit;
  Source:=ActiveTeXSource(Input,FEngine);
  ClassSource:=ExtractFileExt(PackagePath)='.cls';
  LocalSource:=ProjectSource(PackagePath);
  OwnScopes:=Scopes=nil; P:=1; Handlers:=nil;
  try
  while P<=Length(Source) do
  begin
    SkipTeXSpace(Source,P); if P>Length(Source) then Break;
    if Source[P]<>'\' then begin Inc(P); Continue; end;
    if SkipTeXBibResource(Source,P) or ((PackagePath='') and (SkipTeXLiteral(Source,P) or SkipTeXRegisterOutput(Source,P,Self))) then Continue;
    Q:=P; GlobalDefinition:=False;
    if ReadDocumentFont(Source,Q,FontDeclaration) then begin
      P:=Q;
      if FontDeclaration.Alias<>'' then begin
        Cmd:=FontDeclaration.Command; Name:=FontDeclaration.Alias;
        Target:=Find(Name);
        if (Pos('provide',Cmd)=1) and (Target<>nil) and not Target.Undefined then Continue;
        M:=TMacroInfo.Create; M.Name:=Name;
        M.PreviewAdapter:='fontswitch';
        if Pos('CJK',Cmd)>0 then M.Body:='\CJKfamily{'+FontDeclaration.Family+'}'
        else M.Body:='\fontfamily{'+FontDeclaration.Family+'}\selectfont';
        StoreMacro;
      end;
      Continue;
    end;
    Q:=P;
    if LocalSource and ReadEngineConditional(Source,FEngine,Q,A,Count,Self,cmUnspecified,@Unclosed) then begin
      Scan(Copy(Source,A,Count-A),Directory,Depth+1,PackagePath,Scopes,Folders); P:=Q; Continue;
    end;
    if LocalSource and ApplySwitch(Source,P,Scopes) then Continue;
    if ((PackagePath='') or (FSections.Enabled and ClassSource and
      (Copy(Source,P,11)='\setcounter'))) and ReadTeXRegisterAssignment(Source,Q,Assignment,Self) and
      ((PackagePath='') or (Assignment.Name='c@secnumdepth')) then begin
      P:=Q; ApplyRegister(Assignment,Scopes); Continue;
    end;
    Cmd:=ReadDefinitionModifiers(Source,P,GlobalDefinition,ProtectExpansion);
    if LocalSource and (PackagePath<>'') then begin
      if Cmd='endinput' then Break;
      if (Cmd='DeclareOption') or (Cmd='ExecuteOptions') or (Cmd='ProcessOptions') then begin
        PackageOption; Continue;
      end;
    end;
    if (PackagePath='') and FSections.Enabled then begin
      if SectionControl(Cmd) then begin ApplySectionControl(Cmd,Scopes); Continue; end;
      if (SectionIndex(Cmd)>=0) and (SectionTitleAt(Source,P,OperatorStar)>0) then begin
        AdvanceSection(Cmd,OperatorStar,Scopes); Continue;
      end;
    end;
    if (PackagePath='') and (Cmd='begingroup') then begin
      if Scopes=nil then Scopes:=TObjectList.Create(True);
      Scopes.Add(Clone); Continue;
    end;
    if (PackagePath='') and (Cmd='endgroup') then begin
      if (Scopes<>nil) and (Scopes.Count>0) then begin
        AssignDefinitions(TMacroRegistry(Scopes.Last)); Scopes.Delete(Scopes.Count-1);
      end;
      Continue;
    end;
    if (PackagePath<>'') and (Cmd='newif') then begin ReadTeXCommand(Source,P); Continue; end;
    if (ExtractFileName(PackagePath)='wasysym.sty') and
       ((Cmd='ifwasy@compatibility') or (Cmd='ifwasy@euro')) then begin
      Value:=','+FImportOptions.Values['wasysym.sty']+',';
      if ((Cmd='ifwasy@compatibility') and ((Pos(',nointegrals,',Value)>0) or (Pos(',integrals,',Value)>0))) or
         ((Cmd='ifwasy@euro') and (Pos(',noeuro,',Value)>0)) then begin
        N:=1;
        while (P<=Length(Source)) and (N>0) do begin
          SkipTeXSpace(Source,P);
          if Copy(Source,P,1)<>'\' then begin Inc(P); Continue; end;
          Conditional:=ReadTeXCommand(Source,P);
          if Copy(Conditional,1,2)='if' then Inc(N) else if Conditional='fi' then Dec(N);
        end;
      end;
      Continue;
    end;
    if Cmd='hyphenation' then begin
      SetHyphenation(FHyphenation,ReadTeXGroup(Source,P,'{','}')); DefinitionsChanged; Continue;
    end;
    if Cmd='DeclareMathSizes' then begin
      SkipTeXSpace(Source,P); if Copy(Source,P,1)='*' then Inc(P);
      N:=Length(FMathSizes);
      if N>=256 then begin for I:=0 to 3 do ReadTeXArgument(Source,P); Continue; end;
      SetLength(FMathSizes,N+1);
      for I:=0 to 3 do FMathSizes[N,I]:=ReadTeXArgument(Source,P);
      DefinitionsChanged; Continue;
    end;
    if (PackagePath<>'') and (Cmd='DeclareSymbolFont') then begin
      Name:=ReadTeXGroup(Source,P,'{','}'); Encoding:=ReadTeXGroup(Source,P,'{','}');
      Family:=ReadTeXGroup(Source,P,'{','}'); ReadTeXGroup(Source,P,'{','}'); ReadTeXGroup(Source,P,'{','}');
      Font:=TeXPackageFont(Encoding,Family,Directory);
      FSymbolFonts.Values[Name]:=Font; Continue;
    end;
    if (PackagePath<>'') and ((Cmd='DeclareMathSymbol') or (Cmd='DeclareMathDelimiter')) then begin
      Value:=Token; Q:=1; Name:=ReadTeXCommand(Value,Q);
      Spec:=Token; Family:=Token; Slot:=Token;
      Count:=StrToIntDef(Slot,-1); if Copy(Slot,1,1)='"' then Count:=StrToIntDef('$'+Copy(Slot,2,MaxInt),-1);
      Font:=FSymbolFonts.Values[Family]; Family:=''; N:=-1;
      if Cmd='DeclareMathDelimiter' then begin
        Family:=Token; Slot:=Token; N:=StrToIntDef(Slot,-1);
        if Copy(Slot,1,1)='"' then N:=StrToIntDef('$'+Copy(Slot,2,MaxInt),-1);
      end;
      if (Name='') or (Font='') or (Count<0) or (Count>255) then Continue;
      M:=TMacroInfo.Create; M.Name:=Name; M.GlyphFont:=Font; M.GlyphCode:=Count; M.SymbolClass:=Spec;
      if (N>=0) and (N<=255) then begin M.DelimiterFont:=FSymbolFonts.Values[Family]; M.DelimiterCode:=N; end;
      StoreMacro; Continue;
    end;
    if Cmd='let' then begin
      Name:=ReadDefinedName(Source,Cmd,P,Self); SkipTeXSpace(Source,P);
      if Copy(Source,P,1)='=' then begin Inc(P); SkipTeXSpace(Source,P); end;
      Value:=ReadTeXCommand(Source,P); if (Name='') or (Value='') or (Name=Value) then Continue;
      Target:=Find(Value);
      if Target is TDelimiterMacro then begin
        M:=TDelimiterMacro.Create;
        TDelimiterMacro(M).Parts:=TDelimiterMacro(Target).Parts;
      end else M:=TMacroInfo.Create;
      M.Name:=Name; M.Body:='\'+Value;
      NativeAlias:=False;
      M.Undefined:=(Value='relax') or (Value='undefined') or (Value='@undefined');
      if Target<>nil then begin
        M.ArgCount:=Target.ArgCount; M.Signature:=Target.Signature; M.FParameters:=Target.FParameters;
        M.OptionalFirst:=Target.OptionalFirst; M.DefaultArgument:=Target.DefaultArgument;
        M.PreviewAdapter:=Target.PreviewAdapter; M.PreviewName:=Target.PreviewName;
        M.Body:=Target.Body; M.CounterRegister:=Target.CounterRegister; M.IsRegister:=Target.IsRegister; M.RegisterKind:=Target.RegisterKind;
        M.GlyphFont:=Target.GlyphFont; M.GlyphPlan:=Target.GlyphPlan; M.MathGlyphPlan:=Target.MathGlyphPlan;
        M.GlyphCode:=Target.GlyphCode; M.SymbolClass:=Target.SymbolClass;
        M.DelimiterFont:=Target.DelimiterFont; M.DelimiterCode:=Target.DelimiterCode;
        M.Undefined:=Target.Undefined;
        M.ProtectExpansion:=Target.ProtectExpansion; M.DelimitedArguments:=Target.DelimitedArguments;
        M.NativeName:=Target.NativeName;
      end else begin
        M.CounterRegister:=RegisterKey(Value,@M.RegisterKind); M.IsRegister:=M.CounterRegister<>'';
      end;
      if DefaultSectionOutput(Value) then begin
        NativeAlias:=True;
        if (Target=nil) or (M.Body='') then M.Body:=DefaultSectionBody(SectionIndex(Copy(Value,4,MaxInt)),FSections.Chapters);
      end else if not M.Undefined and ((Target=nil) or (Target.PackageSource<>'')) then begin
        NativeAlias:=((Target=nil) or (Target.GlyphFont='')) and TeXSymbol('\'+Value,Family,Count);
        if NativeAlias then begin M.Body:='\'+Value; M.ArgCount:=0; M.GlyphFont:=''; end
        else if IsTextFormat(Value) then begin
          M.Body:='\'+Value+'{#1}'; M.ArgCount:=1; NativeAlias:=True;
        end else if (Value='frac') or (Value='dfrac') or (Value='tfrac') then begin
          M.Body:='\'+Value+'{#1}{#2}'; M.ArgCount:=2; NativeAlias:=True;
        end else if (Value='bmod') or (Value='mod') or (Value='pmod') or (Value='pod') then begin
          M.NativeName:='\'+Value; M.ArgCount:=Ord(Value<>'bmod'); NativeAlias:=True;
        end;
      end;
      StoreMacro;
      if (Find(Name)=M) and (Target<>nil) and not Target.Expandable and not NativeAlias then M.Expandable:=False;
      Continue;
    end;
    if (Cmd='undef') or (Cmd='csundef') or (Cmd='UndefineDocumentCommand') then begin
      Value:=Token; Q:=1; Name:=ReadTeXCommand(Value,Q);
      if (Name='') and (Cmd='csundef') and (Pos('#',Value)=0) then Name:=Value;
      if Name<>'' then begin M:=TMacroInfo.Create; M.Name:=Name; M.Undefined:=True; StoreMacro; end;
      Continue;
    end;
    if (Cmd='sbox') or (Cmd='savebox') or (Cmd='newsavebox') then begin
      Name:=Token; Spec:=''; Value:='c';
      if Cmd='savebox' then begin
        Spec:=ReadTeXGroup(Source,P,'[',']'); Parameters:=ReadTeXGroup(Source,P,'[',']');
        if Parameters<>'' then Value:=Parameters;
      end;
      if Cmd<>'newsavebox' then begin
        Imported:=FreezeBox(ReadTeXGroup(Source,P,'{','}'));
        if Spec<>'' then Imported:='\makebox['+Spec+']['+Value+']{'+Imported+'}' else Imported:='\mbox{'+Imported+'}';
        if (Name<>'') and (Length(Imported)<=65536) and ((FSavedBoxes.Count<256) or (FSavedBoxes.IndexOfName(Name)>=0)) then begin
          FSavedBoxes.Values[Name]:=Imported; DefinitionsChanged;
        end;
      end;
      Continue;
    end;
    if Cmd='newtheorem' then begin
      if not ReadTheoremArguments(Source,P,TheoremArgs) then Continue;
      Name:=TheoremArgs.Name;
      if FTheorems.IndexOf(Name)<0 then begin FTheorems.Add(Name); DefinitionsChanged; end;
      if FTrackDocumentCounters and (PackagePath='') and not TheoremArgs.Starred and (TheoremArgs.Shared='') then begin
        Assignment:=Default(TTeXRegisterAssignment); Assignment.Operation:=ioDeclare;
        Assignment.Name:='c@'+Name; Assignment.Global:=True; ApplyRegister(Assignment,Scopes);
      end;
      Continue;
    end;
    if IsEnvironmentDeclaration(Cmd) then begin
      M:=nil; if LocalSource then M:=TEnvironmentMacro.Create;
      Name:=ReadEnvironmentParts(Source,Cmd,P,TEnvironmentMacro(M));
      if (Name='') or (Pos('#',Name)>0) or
         (((Cmd='provideenvironment') or (Cmd='ProvideDocumentEnvironment')) and
          ((FEnvironments.IndexOf(Name)>=0) or IsDefined(Name))) then begin M.Free; Continue; end;
      if FEnvironments.IndexOf(Name)<0 then begin FEnvironments.Add(Name); DefinitionsChanged; end;
      if M<>nil then begin
        M.PackageSource:=PackagePath;
        if M.Expandable then Store(M) else M.Free;
      end;
      Continue;
    end;
    if (PackagePath<>'') and SkipLiteralArguments(Source,Cmd,P) then Continue;
    if Cmd='begin' then begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if (Cmd='PassOptionsToPackage') or (Cmd='PassOptionsToClass') then begin
      PackageOptions:=ReadTeXGroup(Source,P,'{','}');
      if LocalSource and (Pos('\CurrentOption',PackageOptions)>0) and
        ExpandDefinitionBody(PackageOptions,Value) then PackageOptions:=Value;
      Name:=Trim(ReadTeXGroup(Source,P,'{','}'));
      if (Name<>'') and (Pos('\',Name)=0) then begin
        if Cmd='PassOptionsToPackage' then Name:=Name+'.sty' else Name:=Name+'.cls';
        AddImportOptions(Name,PackageOptions);
      end;
      Continue;
    end;
    if IsTeXInputCommand(Cmd) or IsPackageCommand(Cmd) or
      (Cmd='documentclass') or (Cmd='LoadClass') or (Cmd='RequirePackageWithOptions') or
      (Cmd='LoadClassWithOptions') then
    begin
      InputFile:=IsTeXInputCommand(Cmd); SkipTeXSpace(Source,P);
      PackageOptions:='';
      if (Cmd='RequirePackageWithOptions') or (Cmd='LoadClassWithOptions') then begin
        PackageOptions:=FImportOptions.Values[ExtractFileName(PackagePath)];
        Cmd:=Copy(Cmd,1,Length(Cmd)-Length('WithOptions'));
      end else if (P<=Length(Source)) and (Source[P]='[') then PackageOptions:=StripTeXComments(ReadTeXGroup(Source,P,'[',']'));
      if InputFile then begin
        InputSpec:=ReadTeXInput(Source,Cmd,P);
        Search:=Folders;
        if Search=nil then Search:=TStringArray.Create(FSourceDirectory);
        if IsTeXImportCommand(Cmd) or (Length(Search)>1) or (Cmd='subfile') or (Cmd='subfileinclude') then
          Value:=InputSpec.Resolve(Directory,Search,Nested)
        else begin Value:=InputSpec.Name; Nested:=Search; end;
      end else Value:=StripTeXComments(ReadTeXGroup(Source,P,'{','}'));
      PackageFile:=not InputFile or (PackagePath<>'');
      I:=1;
      while I<=Length(Value) do begin
        if InputFile then begin Path:=Trim(Value); I:=Length(Value)+1; end
        else Path:=NextTeXListItem(Value,I);
        if Path='' then Continue;
        if (Path[1]='\') and (Copy(Path,1,2)<>'\\') then Continue;
        if ExtractFileExt(Path)='' then
          if IsPackageCommand(Cmd) then Path:=Path+'.sty'
          else if (Cmd='documentclass') or (Cmd='LoadClass') then Path:=Path+'.cls' else Path:=Path+'.tex';
        ImportName:=Path;
        if (ImportName='beamer.cls') or (ImportName='ctexbeamer.cls') then FPresentation:=True;
        if (Cmd='documentclass') or ((Cmd='LoadClass') and FSections.Enabled) then begin
          case ImportName of
            'letter.cls','minimal.cls','scrlttr2.cls':FLastHeading:=-1;
            'beamer.cls','ctexbeamer.cls':FLastHeading:=SectionIndex('subsubsection');
            else if Cmd='documentclass' then FLastHeading:=High(SectionNames);
          end;
          Chapters:=(ImportName='book.cls') or (ImportName='report.cls') or (ImportName='amsbook.cls') or
            (ImportName='scrbook.cls') or (ImportName='scrreprt.cls') or (ImportName='memoir.cls') or
            (ImportName='ctexbook.cls') or (ImportName='ctexrep.cls');
          if (Cmd='documentclass') or Chapters then FSections:=InitialSectionState(Chapters,3-Ord(Chapters));
        end;
        if FileExists(FSourceDirectory+Path) then Path:=ExpandFileName(FSourceDirectory+Path)
        else Path:=ResolveTeXSource(Path,Directory);
        FImports.Values[Directory+'|'+ImportName]:=Path;
        if not InputFile then AddImportOptions(ImportName,PackageOptions);
        if (Cmd='documentclass') or (ImportName='amsmath.sty') or (ImportName='mathtools.sty') then begin
          if (ImportName='amsart.cls') or (ImportName='amsbook.cls') or (ImportName='amsproc.cls') or
             HasOptions(ImportName,'leqno') then FLeftTags:=True;
          if HasOptions(ImportName,'reqno') then FLeftTags:=False;
          if HasOptions(ImportName,'fleqn') then FFlushMath:=True;
        end;
        case ImportName of
          'amsmath.sty','mathtools.sty','empheq.sty','amsart.cls','amsbook.cls','amsproc.cls':FAMSMath:=True;
          'beamer.cls','ctexbeamer.cls':if not TeXListContains(PackageOptions,'noamsmath') then FAMSMath:=True;
        end;
        { The kernel loads OMX/cmex at its design size. These packages
          install size-dependent shapes unless cmex10 was requested. }
        case ImportName of
          'amsmath.sty','amsfonts.sty','amssymb.sty','mathtools.sty',
          'beamer.cls','ctexbeamer.cls','amsart.cls','amsbook.cls','amsproc.cls','empheq.sty':
            FScaledExtension:=not (HasOptions('amsmath.sty','cmex10') or HasOptions('amsfonts.sty','cmex10') or
              HasOptions('amssymb.sty','cmex10') or TeXListContains(FClassOptions,'cmex10'));
          'exscale.sty':FScaledExtension:=True;
        end;
        if Cmd='documentclass' then FClassOptions:=FImportOptions.Values[ImportName];
        { The generated symbol index resolves the package's conditional declaration wrappers.
          Project-local styles always supply their own declarations. }
        if (ImportName='stmaryrd.sty') and not ProjectSource(Path) and
           (HasOptions(ImportName,'only') or HasOptions(ImportName,'heavycircles')) and
           LoadBundledText('stmaryrd.tsv',nil) then Path:='';
        if IsPackageCommand(Cmd) then InstallPackagePreview(ImportName,Path);
        if FileExists(Path) and (FVisited.IndexOf(Path)<0) then
        begin
          { Dependency limits must not hide a later explicitly requested
            package merely because an earlier package has many imports. }
          if (PackagePath<>'') and ((FVisited.Count>=64) or (FReadBytes>=2*1024*1024)) then Continue;
          FVisited.Add(Path);
          Imported:=ReadTeXSource(Path,ProjectSource(Path));
          if (Length(Imported)>2*1024*1024) or
            ((PackagePath<>'') and (FReadBytes+Length(Imported)>2*1024*1024)) then Continue;
          Inc(FReadBytes,Length(Imported));
          if PackageFile then Scan(Imported,ExtractFileDir(Path),Depth+1,Path)
          else Scan(Imported,ExtractFileDir(Path),Depth+1,'',Scopes,Nested);
          if IsPackageCommand(Cmd) then InstallPackagePreview(ImportName,Path);
        end;
        if (ImportName='wasysym.sty') and HasOptions(ImportName,'integrals') then begin
          if Path='' then Path:=ImportName;
          Scan('\let\int\wasy@int\let\iint\wasy@iint\let\iiint\wasy@iiint\let\oint\wasy@oint\let\oiint\wasy@oiint',Directory,Depth+1,Path);
        end;
        if (Cmd='documentclass') and not FSections.Chapters and (Find('chapter')<>nil) then
          FSections.Chapters:=True;
      end;
      Continue;
    end;
    if not IsCommandDeclaration(Cmd) then Continue;
    Delimiters:=PairedDeclaration(Cmd);
    OperatorStar:=(P<=Length(Source)) and (Source[P]='*'); if OperatorStar then Inc(P);
    Name:=ReadDefinedName(Source,Cmd,P,Self);
    if Name='' then Continue;
    if Delimiters then begin
      M:=TDelimiterMacro.Create; M.Name:=Name;
      ReadPairedDeclaration(Cmd,Source,P,TDelimiterMacro(M));
      StoreMacro; Continue;
    end;
    M:=TMacroInfo.Create; M.Name:=Name;
    M.ProtectExpansion:=ProtectExpansion or (Cmd='DeclareRobustCommand') or (Pos('robustcmd',Cmd)>0) or
      (IsDocumentCommand(Cmd) and (Pos('Expandable',Cmd)=0));
    SkipTeXSpace(Source,P);
    if Pos('DocumentCommand',Cmd)>0 then
    begin
      AssignSignature(M,ReadTeXGroup(Source,P,'{','}'),Signatures);
    end
    else if IsPrimitiveDefinition(Cmd) or (Cmd='@namedef') then
    begin
      Q:=P;
      M.DelimitedArguments:=ReadPrimitiveParameters(Source,P,M.ArgCount);
      if M.DelimitedArguments and (PackagePath='') then M.Signature:=StripTeXComments(Copy(Source,Q,P-Q));
    end
    else ReadClassicArguments(Source,P,M);
    M.Body:=ReadTeXGroup(Source,P,'{','}');
    if LocalSource and ((Cmd='edef') or (Cmd='xdef')) and ExpandDefinitionBody(M.Body,Value) then M.Body:=Value;
    if Cmd='DeclareMathOperator' then begin
      M.SymbolClass:='\mathop';
      if OperatorStar then M.Body:='\operatorname*{'+M.Body+'}'
      else M.Body:='\operatorname{'+M.Body+'}';
    end;
    StoreMacro;
  end;
  finally Handlers.Free; if OwnScopes then Scopes.Free; end;
end;
initialization
  RegistryCache:=TObjectList.Create(True);
finalization
  RegistryCache.Free;
end.
