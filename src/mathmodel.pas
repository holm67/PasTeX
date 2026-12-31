unit MathModel;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}{$modeswitch advancedrecords}
interface
uses Classes, SysUtils, TeXMacros, SourceRanges;
type
  TMathKind = (mkRow, mkText, mkFraction, mkRoot, mkSup, mkSub, mkGroup, mkRaw,
    mkCommand, mkOptional, mkEnvironment, mkMatrix, mkCases, mkAligned,
    mkIndexedRoot, mkAccent, mkBinomial, mkProse, mkFormula, mkTextCommand,
    mkTable, mkTableRow, mkTableCell, mkDefinition, mkUnknownCommand, mkComment, mkVerbatim, mkDiagram, mkSource);
  TNodeChildren=record
  private
    FItems:array of TObject;
    FCount:Integer;
    FBorrowed:Boolean;
    function GetItem(Index:Integer):TObject; inline;
    procedure SetOwnsObjects(Value:Boolean);
  public
    function Add(Item:TObject):Integer;
    procedure Insert(Index:Integer; Item:TObject);
    function Extract(Item:TObject):TObject;
    function Take(Index:Integer):TObject;
    function SplitOff(First:Integer):TNodeChildren;
    function Transfer(Index:Integer; var Destination:TNodeChildren):TObject;
    function IndexOf(Item:TObject):Integer; inline;
    function Last:TObject; inline;
    function AllocatedBytes:Int64;
    procedure Clear;
    property Count:Integer read FCount;
    property Items[Index:Integer]:TObject read GetItem; default;
    property OwnsObjects:Boolean write SetOwnsObjects;
  end;
  {$push}{$packenum 1}
  TMathSlot=(msUnchecked,msCaret,msEmptyCell,msTrailingRow);
  {$pop}
  TMathNode = class
  public
    Kind: TMathKind;
    ListMode:TTeXConditionalMode;
    Text, Prefix, Suffix: string;
    Parent: TMathNode;
    PreviewOrigin:TMathNode; { non-owning source of a copied preview argument }
    SourcePreview:TMathNode;
    Children: TNodeChildren;
    ID,DefinitionArgument,PreviewChars,PreviewFirst,PreviewPrefix,PreviewSuffix,DiagramField: Integer;
    OptionalDefault,NativePackage,LiteralArguments,Hidden,PreviewAtomic,SourceEditing,SourceExpanded,SourceCollapsed,TextMode,SectionChange,LayoutChange: Boolean;
    Slot:TMathSlot;
    SourceStamp:QWord;
    SourceOffset,SourceLength:Integer;
    constructor Create(AKind: TMathKind; const AText: string = '');
    destructor Destroy; override;
    function Add(N: TMathNode): TMathNode;
    procedure ReplaceChild(Index:Integer; N:TMathNode);
    procedure AdoptChildren(FromNode:TMathNode; First:Integer=0);
    function SourceStart:Integer; inline;
    function BodyLength:Integer; inline;
    function BodySource(const Source:string):string;
    function TeX: string;
    function MatchesSource(const Source:string; First:Integer=0; After:Integer=-1):Boolean;
    function FractionStart:Integer;
    function RowBreak:Boolean; inline;
    function GridSeparator:Boolean; inline;
    function Intertext:Boolean; inline;
    function DisplayBreak:Boolean; inline;
    function EquationMark:Boolean; inline;
    function HasDefinitionFields:Boolean; inline;
  end;
  TDelimitedArgument=class(TMathNode)
    Opening,Closing:string;
    Leading,Number:Integer;
  end;
  TInfixFraction=class(TMathNode)
    Opening,Closing,Thickness:string;
  end;
  TMathTextParser=function(const Source:string; Macros:TMacroRegistry):TMathNode;
  TMathSpan = record
    First, After: Integer;  { Outer byte range [First, After), including delimiters. }
    Start, Count: Integer;
    Environment: string;
    DisplayMath: Boolean;
  end;
  TMathSpans = array of TMathSpan;
  { Cache offsets only during a read pass; public tree edits remain valid
    outside the scope without retaining another serialized source string. }
  TMathSourceIndex=class
  private
    Previous:QWord;
  public
    constructor Create(Root:TMathNode);
    class function ForRead(Root:TMathNode):TMathSourceIndex; static;
    destructor Destroy; override;
  end;
  { A non-owning lookup for a parsed tree. Sparse external IDs fall back to
    the field list rather than allocating memory proportional to an ID. }
  TMathFieldIndex=class
  private
    FFields:TList;
    FNodes:array of TMathNode;
    FBase:Integer;
  public
    procedure Build(Fields:TList);
    function Find(ID:Integer):TMathNode;
  end;
function DefinitionNode(const Source:string):TMathNode;
function InlineLiteralGroup(Node:TMathNode):Boolean;
function InlineLiteralNode(const Source,Command:string; Start:Integer; var P:Integer; Limit:Integer):TMathNode;
function ParameterNode(const Source:string; var Position:Integer; Limit:Integer;
  const Arg:TDocumentParameter; out Span:TArgumentRange; Literal:Boolean):TMathNode;
function RegisterOutputNode(const Source:string; var Position:Integer; Limit:Integer;
  Registry:TMacroRegistry; Kind:TMathKind):TMathNode;
const MathTextKinds=[mkText,mkRaw,mkCommand,mkProse,mkTextCommand];
function ReferenceNode(const Source,Command:string; Start:Integer; var P:Integer; Limit:Integer;
  FieldKind:TMathKind):TMathNode;
function SourceCommand(const Code:string; Editing:Boolean=False):TMathNode;
function CommentNode(const Source:string; var Position:Integer; Limit:Integer):TMathNode;
procedure StartPreviewCommand(Node:TMathNode; Info:TMacroInfo; const Source:string; var P:Integer; Limit:Integer);
procedure ReadPreviewSeparator(Node:TMathNode; Info:TMacroInfo; Index:Integer; const Source:string; var P:Integer; Limit:Integer);
function ArgumentContent(Arg:TMathNode):string;
function ArgumentNumber(Arg:TMathNode; Index:Integer):Integer; inline;
function RefreshArgumentDefaults(Node:TMathNode; Info:TMacroInfo):Boolean;
procedure FinishPreviewCommand(Node:TMathNode; Info:TMacroInfo; Scope:TMacroRegistry;
  const Source:string; var P:Integer; Limit:Integer);
function MathEnvironmentName(Node:TMathNode):string;
function MathPreviewNode(Node:TMathNode):TMathNode;
function IsFigureNode(Node:TMathNode):Boolean;
function IsBoxNode(Node:TMathNode):Boolean;
function MathTextActive:Boolean; inline;
function OuterMathMode(Display:Boolean; const Environment:string):Boolean;
function ParseMath(const Source: string; out Root: TMathNode; out Error: string;
  Macros:TMacroRegistry=nil; Tolerant:Boolean=False; TextParser:TMathTextParser=nil;
  AncestorScopes:TList=nil; OuterDisplay:Boolean=False):Boolean;
procedure PrepareCommutativeDiagrams(Node:TMathNode; Macros:TMacroRegistry; TextParser:TMathTextParser=nil);
function FindMath(const Source:string; StartAt:Integer=1; FirstOnly:Boolean=False):TMathSpans;
function SymbolDisplay(const Command: string): string;
function IsNamedMathOperator(const Command:string):Boolean;
function MathOperatorHasLimits(const Command:string):Boolean;
function TextToTeX(const Value: string): string;
procedure MathFields(Root:TMathNode; Fields:TList);
procedure FoldMathSource(Root:TMathNode; const Ranges:TSourceRanges);
function InstrumentMath(Root:TMathNode):string;
function MathSourceOffset(N:TMathNode):Integer;
function MathSourceLength(N:TMathNode):Integer;
function ScriptBoundaryEnd(Root:TMathNode; Offset:Integer; IncludeBase:Boolean=False):Integer;
function MissingOptionalArgument(Node:TMathNode):TMathNode;
function SuppliedDefault(Node:TMathNode):Boolean;
function OmitDefaultArgument(Root:TMathNode; var Caret:Integer; out ResumeCaret:Integer;
  CommandStart:Integer=-1; Anchor:PInteger=nil; Focus:PInteger=nil):Boolean;
function IsEmptyMathArgument(Node:TMathNode):Boolean;
function HasEmptyMathArgument(Node:TMathNode):Boolean;
function MathArgumentCount(const Command:string):Integer;
function MatchingRight(const Left:string):string;
function IsDelimiterGroup(Node:TMathNode):Boolean;
function IsStandaloneMathGroup(Node:TMathNode):Boolean;
function IsInlineFormula(Node:TMathNode):Boolean;
function HasStandaloneMathGroup(Node:TMathNode):Boolean;
function MathTemplate(Kind:TMathKind):string;
implementation
uses StrUtils, TeXFontData, TeXTables, CommandDefinition, TeXPackagePreview, MathCommands, CommutativeDiagrams, TeXBibliography, MathSpacing, BeamerModel, TeXDimensions;
threadvar ActiveSourceStamp,NextSourceStamp:QWord;
          TextParserDepth:Integer;
function MathTextActive:Boolean;
begin Result:=TextParserDepth<>0; end;
function OuterMathMode(Display:Boolean; const Environment:string):Boolean;
begin Result:=Display and not (EquationKind(Environment) in GridEquations); end;
function InlineLiteralGroup(Node:TMathNode):Boolean;
var P:Integer;
begin
  P:=1;
  Result:=(Node.Kind=mkGroup) and ((Node.Text='\verb') or ((Length(Node.Prefix)>1) and
    (Node.Prefix[2] in ['v','V','l','m']) and IsInlineLiteral(ReadBodyCommand(Node.Prefix,P))));
end;
function InlineLiteralNode(const Source,Command:string; Start:Integer; var P:Integer; Limit:Integer):TMathNode;
var First,After:Integer;
begin
  if not ReadInlineLiteral(Source,Command,P,First,After,Limit) then Exit(nil);
  Result:=TMathNode.Create(mkGroup);
  Result.Prefix:=Copy(Source,Start,First-Start);
  Result.Add(TMathNode.Create(mkProse,Copy(Source,First,After-First)));
  Result.Suffix:=Copy(Source,After,P-After);
end;
function CommentNode(const Source:string; var Position:Integer; Limit:Integer):TMathNode;
var First:Integer;
begin
  First:=Position; Position:=TeXLineEnd(Source,Position,Limit);
  if Position<=Limit then begin
    if (Position<Limit) and (Source[Position]=#13) and (Source[Position+1]=#10) then Inc(Position);
    Inc(Position);
  end;
  Result:=TMathNode.Create(mkComment);
  Result.Add(TMathNode.Create(mkProse,Copy(Source,First,Position-First)));
end;
function ReferenceNode(const Source,Command:string; Start:Integer; var P:Integer; Limit:Integer;
  FieldKind:TMathKind):TMathNode;
var Q,Open:Integer; Value:string; Field:TMathNode; Closed:Boolean;
begin
  Result:=nil; Q:=P;
  if Command='label' then begin
    ReadTeXGroup(Source,Q,'[',']'); SkipTeXSpace(Source,Q); Open:=Q;
    if (Q>Limit) or (Source[Q]<>'{') then Exit;
    Value:=ReadTeXGroup(Source,Q,'{','}',False,@Closed);
    if Q-1>Limit then Exit;
    Result:=TMathNode.Create(mkCommand,Copy(Source,Start,P-Start));
    Field:=Result.Add(TMathNode.Create(mkGroup));
    Field.Prefix:=Copy(Source,P,Open-P+1);
    Field.Add(TMathNode.Create(FieldKind,Value));
    if Closed then Field.Suffix:='}';
  end else if IsLabelReference(Command) then begin
    if (Q<=Limit) and (Source[Q]='*') then Inc(Q);
    SkipTeXSpace(Source,Q);
    if (Q>Limit) or (Source[Q]<>'{') then Exit;
    Q:=P; ReadReferenceKeys(Source,Command,Q);
    if Q-1>Limit then Exit;
    Result:=TMathNode.Create(mkTextCommand,Copy(Source,Start,Q-Start));
  end else Exit;
  P:=Q;
end;
function SourceCommand(const Code:string; Editing:Boolean):TMathNode;
begin
  Result:=TMathNode.Create(mkUnknownCommand); Result.SourceEditing:=Editing;
  Result.Add(TMathNode.Create(mkProse,Code));
end;
procedure StartPreviewCommand(Node:TMathNode; Info:TMacroInfo; const Source:string; var P:Integer; Limit:Integer);
var Modifier,Value:string; Q:Integer;
begin
  if Info=nil then Exit;
  Node.NativePackage:=Info.PreviewName<>'';
  if (Info.PreviewAdapter='box') and IsPrimitiveBox(Info.PreviewName) then begin
    Q:=P;
    if ReadTeXBoxDimension(Source,Q,Modifier,Value) and (Q<=Limit) and (Value<>'') then begin
      Node.Text:=Node.Text+Copy(Source,P,Q-P); P:=Q;
    end;
  end else if Info is TDelimiterMacro then begin
    Modifier:=TDelimiterMacro(Info).ReadModifier(Source,P,Limit);
    if Modifier<>'' then Node.Add(TMathNode.Create(mkRaw,Modifier)).Hidden:=True;
  end else if (Info.PreviewAdapter='derivative') and (P<=Limit) and (Source[P]='*') then begin
    Node.Text:=Node.Text+'*'; Inc(P);
  end;
end;

procedure ReadPreviewSeparator(Node:TMathNode; Info:TMacroInfo; Index:Integer; const Source:string; var P:Integer; Limit:Integer);
var Q:Integer;
begin
  if (Index<>3) or (Info=nil) or (Info.PreviewAdapter<>'derivative') then Exit;
  Q:=P; SkipTeXSpace(Source,Q);
  if (Q>Limit) or not (Source[Q] in ['/','!']) then Exit;
  while (Q<=Limit) and (Source[Q] in ['/','!']) do Inc(Q);
  Node.Add(TMathNode.Create(mkRaw,Copy(Source,P,Q-P))); P:=Q;
end;

function ArgumentContent(Arg:TMathNode):string;
var P:Integer;
begin
  Result:=Arg.TeX;
  if Arg.Kind in [mkGroup,mkOptional] then
    Result:=Copy(Result,Length(Arg.Prefix)+1,Length(Result)-Length(Arg.Prefix)-Length(Arg.Suffix))
  else begin
    P:=1; SkipTeXSpace(Result,P);
    if P>1 then Delete(Result,1,P-1);
  end;
end;

function ArgumentNumber(Arg:TMathNode; Index:Integer):Integer;
begin
  if (Arg is TDelimitedArgument) and (TDelimitedArgument(Arg).Number>0) then
    Result:=TDelimitedArgument(Arg).Number else Result:=Index;
end;

function RefreshArgumentDefaults(Node:TMathNode; Info:TMacroInfo):Boolean;
var Values,Defaults:TTeXArgumentValues; Missing:TTeXArgumentSet; I,J:Integer; Arg:TMathNode;
begin
  if not Info.HasLinkedDefaults then Exit(True);
  if Node.Children.Count<Info.ArgCount then Exit(False);
  Missing:=[];
  for J:=1 to Info.ArgCount do begin
    Arg:=TMathNode(Node.Children[J-1]); I:=ArgumentNumber(Arg,J);
    if (Arg.Kind=mkOptional) and (Arg.Prefix='') then begin
      Values[I]:=ParameterDefault(Info.Parameter(I)); Include(Missing,I);
    end else if Info.Parameter(I).Kind in FlagParameters then begin
      if Arg.Text='' then Values[I]:='\BooleanFalse' else Values[I]:='\BooleanTrue';
    end else Values[I]:=ArgumentContent(Arg);
  end;
  Result:=Info.ResolveDefaults(Values,Missing,Defaults);
  if Result then for I:=1 to Info.ArgCount do begin
    Arg:=TMathNode(Node.Children[I-1]);
    if Arg.OptionalDefault then Arg.Text:=Defaults[ArgumentNumber(Arg,I)];
  end;
end;

procedure FinishPreviewCommand(Node:TMathNode; Info:TMacroInfo; Scope:TMacroRegistry;
  const Source:string; var P:Integer; Limit:Integer);
var Code:string; I,Count:Integer;
  procedure Literal;
  begin
    Code:=Node.TeX; Node.Children.Clear; Node.Kind:=mkUnknownCommand;
    Node.Text:=''; Node.Prefix:=''; Node.Suffix:=''; Node.NativePackage:=False;
    Node.Add(TMathNode.Create(mkProse,Code));
  end;
begin
  if Info=nil then Exit;
  if Info.DelimitedArguments then begin
    if Info.ArgCount=0 then begin
      I:=P;
      if Info.ReadFixedSuffix(Source,P,Limit) then Node.Suffix:=Copy(Source,I,P-I) else Literal;
    end else if Node.Children.Count<Info.ArgCount then Literal;
    Exit;
  end;
  if not RefreshArgumentDefaults(Node,Info) then begin Literal; Exit; end;
  if not Node.NativePackage then Exit;
  Count:=Node.Children.Count;
  for I:=0 to Node.Children.Count-1 do if TMathNode(Node.Children[I]).Kind=mkRaw then Dec(Count);
  if (Count<Info.ArgCount) or not PackagePreviewSupported(Info.PreviewAdapter,Info.PreviewName,Node.TeX) then begin
    Literal; Exit;
  end;
  case Info.PreviewAdapter of
    'space':begin Code:=Node.TeX; Node.Children.Clear; Node.Text:=Code; end;
    'savedbox':begin
      Code:=Node.TeX; Node.Children.Clear; Node.Kind:=mkTextCommand;
      Node.Text:=Code; Node.Prefix:=''; Node.Suffix:=''; Node.NativePackage:=False;
    end;
    'metadata','directive':begin
      if (Scope<>nil) and (Info.PreviewAdapter='metadata') then Scope.ApplyDefinitions(Node.TeX);
      Literal;
    end;
  end;
end;
function RegisterOutputNode(const Source:string; var Position:Integer; Limit:Integer;
  Registry:TMacroRegistry; Kind:TMathKind):TMathNode;
var P:Integer; Value:string;
begin
  Result:=nil; P:=Position;
  if (Registry<>nil) and Registry.ReadRegisterOutput(Source,P,Value) and (P<=Limit) then begin
    Result:=TMathNode.Create(Kind,Copy(Source,Position,P-Position)); Result.NativePackage:=True;
  end else begin
    P:=Position;
    if not SkipTeXRegisterOutput(Source,P,Registry) or (P>Limit) then Exit;
    Result:=SourceCommand(Copy(Source,Position,P-Position));
  end;
  Position:=P;
end;
function MathPreviewNode(Node:TMathNode):TMathNode;
begin
  Result:=Node;
  while (Result<>nil) and (Result.Kind=mkSource) and (Result.SourcePreview<>nil) do Result:=Result.SourcePreview;
end;
function IsBoxNode(Node:TMathNode):Boolean;
var P:Integer; Name,Code:string;
begin
  Result:=False; if Node=nil then Exit;
  if not (Node.Kind in [mkCommand,mkTextCommand,mkGroup,mkUnknownCommand,mkEnvironment]) then Exit;
  if Node.Kind=mkEnvironment then Name:=Node.Text else begin
    Code:=Node.Text; if Code='' then Code:=Node.Prefix;
    if (Code='') and (Node.Children.Count>0) then Code:=TMathNode(Node.Children[0]).Text;
    P:=1; Name:=ReadTeXCommand(Code,P); if Name='begin' then Name:=ReadTeXGroup(Code,P,'{','}');
  end;
  Result:=(Name='mbox') or (Name='fbox') or (Name='makebox') or (Name='framebox') or
    IsGraphicBox(Name) or (Name='adjustbox') or
    (Name='parbox') or (Name='raisebox') or (Name='boxed') or (Name='colorbox') or
    (Name='fcolorbox') or (Name='hbox') or (Name='vbox') or (Name='vtop') or
    (Name='minipage') or (Name='tcolorbox');
end;
procedure TMathFieldIndex.Build(Fields:TList);
var I,Last:Integer; N:TMathNode; Span:Int64;
begin
  FFields:=Fields; FNodes:=nil; FBase:=MaxInt; Last:=Low(Integer);
  if Fields=nil then Exit;
  for I:=0 to Fields.Count-1 do begin
    N:=TMathNode(Fields[I]);
    if N.ID<FBase then FBase:=N.ID;
    if N.ID>Last then Last:=N.ID;
  end;
  Span:=Int64(Last)-FBase+1;
  if (Span<=0) or (Span>Int64(Fields.Count)*8) then Exit;
  SetLength(FNodes,Span);
  for I:=0 to Fields.Count-1 do begin
    N:=TMathNode(Fields[I]); FNodes[Int64(N.ID)-FBase]:=N;
  end;
end;
function TMathFieldIndex.Find(ID:Integer):TMathNode;
var I:Integer; Position:Int64;
begin
  Result:=nil;
  if Length(FNodes)>0 then begin
    Position:=Int64(ID)-FBase;
    if (Position>=0) and (Position<Length(FNodes)) then Result:=FNodes[Position];
    Exit;
  end;
  if FFields<>nil then for I:=0 to FFields.Count-1 do
    if TMathNode(FFields[I]).ID=ID then Exit(TMathNode(FFields[I]));
end;
function IsFigureNode(Node:TMathNode):Boolean;
var P:Integer; Source,Name,Command:string;
begin
  Result:=False; if Node=nil then Exit;
  if Node.Kind=mkDiagram then Exit(True);
  if Node.Kind=mkTextCommand then Exit((Pos('\includegraphics',Node.Text)=1) or (Pos('\includepdf',Node.Text)=1));
  if Node.Kind=mkEnvironment then Name:=Node.Text
  else if Node.Kind=mkUnknownCommand then begin
    Source:=Node.TeX; P:=1; SkipTeXSpace(Source,P);
    Command:=ReadTeXCommand(Source,P);
    if (Command='xymatrix') or (Copy(Command,1,9)='xymatrix@') then Exit(True);
    if Command<>'begin' then Exit;
    Name:=ReadTeXGroup(Source,P,'{','}');
  end else Exit;
  Result:=(Name='figure') or (Name='figure*') or (Name='wrapfigure') or (Name='tikzpicture') or (Name='circuitikz') or (Name='pgfpicture') or
    (Name='picture') or (Name='tikzcd') or (Name='xy');
end;
function SuppliedDefault(Node:TMathNode):Boolean;
begin
  Result:=(Node<>nil) and (Node.Kind=mkOptional) and Node.OptionalDefault and
    ((Node.Suffix<>'') or ((Node is TDelimitedArgument) and
     (Length(Node.Prefix)>TDelimitedArgument(Node).Leading)));
end;
function OmitDefaultArgument(Root:TMathNode; var Caret:Integer; out ResumeCaret:Integer;
  CommandStart:Integer; Anchor:PInteger; Focus:PInteger):Boolean;
var Command,Current,Argument:TMathNode; I,First,Last,Leading,Start,Q:Integer; Opening,Source,Prefix:string;
  procedure Adjust(var Offset:Integer);
  begin
    if Offset>=Last then Dec(Offset,Last-First) else if Offset>=First then Offset:=First;
  end;
  function AtCaret(Node:TMathNode):TMathNode;
  var J,A:Integer;
  begin
    Result:=nil;
    if (CommandStart>=0) and (Node.Kind in [mkCommand,mkEnvironment]) and (Node.SourceStart=CommandStart) then begin
      for J:=0 to Node.Children.Count-1 do begin
        Result:=TMathNode(Node.Children[J]);
        if SuppliedDefault(Result) and (ArgumentContent(Result)=Result.Text) then Exit;
      end;
      Result:=nil; Exit;
    end;
    if SuppliedDefault(Node) and (Node.Parent<>nil) and (Node.Parent.Kind in [mkCommand,mkEnvironment]) then begin
      A:=MathSourceOffset(Node);
      if (Caret>=A) and (Caret<=A+Length(ArgumentContent(Node))) then Exit(Node);
    end;
    if Node.Kind=mkDefinition then Exit;
    for J:=0 to Node.Children.Count-1 do begin
      Result:=AtCaret(TMathNode(Node.Children[J])); if Result<>nil then Exit;
    end;
  end;
begin
  Result:=False; ResumeCaret:=-1; Current:=AtCaret(Root);
  if (Current=nil) or (ArgumentContent(Current)<>Current.Text) then Exit;
  Command:=Current.Parent;
  for I:=Command.Children.Count-1 downto 0 do begin
    Argument:=TMathNode(Command.Children[I]);
    if not SuppliedDefault(Argument) or (ArgumentContent(Argument)<>Argument.Text) then Continue;
    if Argument is TDelimitedArgument then begin
      Opening:=TDelimitedArgument(Argument).Opening;
      if TDelimitedArgument(Argument).Number>0 then Delete(Opening,Length(Opening),1);
      Leading:=TDelimitedArgument(Argument).Leading;
    end else begin Opening:='['; Leading:=Length(Argument.Prefix)-1; end;
    Start:=MathSourceOffset(Argument);
    First:=Start-Length(Argument.Prefix)+Leading; Last:=Start+Length(Argument.Text)+Length(Argument.Suffix);
    { A following delimiter would take the omitted slot. A following
      letter can instead join the control word, so preserve a separator. }
    Source:=Root.TeX; Q:=Last+1; SkipTeXSpace(Source,Q);
    if Copy(Source,Q,Length(Opening))=Opening then Continue;
    Prefix:=Copy(Argument.Prefix,1,Leading);
    if (Last<Length(Source)) and (Source[Last+1] in ['A'..'Z','a'..'z','@']) and
       EndsTeXControlWord(Source,First) then begin Prefix:=Prefix+' '; Inc(First); end;
    if (Argument=Current) and (Caret>=Start) and (Caret<=Start+Length(Argument.Text)) then ResumeCaret:=Caret-Start;
    Adjust(Caret); if Anchor<>nil then Adjust(Anchor^); if Focus<>nil then Adjust(Focus^);
    Argument.Prefix:=Prefix; Argument.Suffix:='';
    Argument.Children.Clear; Argument.Add(TMathNode.Create(mkText)); Result:=True;
  end;
end;
function MissingOptionalArgument(Node:TMathNode):TMathNode;
begin
  Result:=nil;
  while Node<>nil do begin
    if (Node.Kind=mkOptional) and (Node.Prefix='') and (Node.Parent<>nil) and
       ((Node.Parent.Kind=mkCommand) or ((Node.Parent.Kind=mkEnvironment) and (Node is TDelimitedArgument))) then Exit(Node);
    Node:=Node.Parent;
  end;
end;
const
  Commands: array[0..30] of string = ('alpha','beta','gamma','delta','theta','lambda',
    'mu','pi','rho','sigma','phi','omega','infty','sum','prod','int','partial','nabla',
    'times','cdot','pm','leq','geq','neq','in','to','surd','varepsilon','Gamma','varphi','epsilon');
  Symbols: array[0..30] of string = ('α','β','γ','δ','θ','λ','μ','π','ρ','σ','ϕ','ω',
    '∞','∑','∏','∫','∂','∇','×','·','±','≤','≥','≠','∈','→','√','ε','Γ','φ','ϵ');
function TNodeChildren.GetItem(Index:Integer):TObject;
begin
  if (Index<0) or (Index>=FCount) then raise EListError.CreateFmt('Invalid child index %d',[Index]);
  Result:=FItems[Index];
end;
function TNodeChildren.Add(Item:TObject):Integer;
begin
  { Most groups contain just one child. Grow the pointer array only as
    needed and keep the ownership flag through Clear for overlay rows. }
  if FCount=Length(FItems) then SetLength(FItems,FCount+1+FCount div 2);
  Result:=FCount; FItems[Result]:=Item; Inc(FCount);
end;
procedure TNodeChildren.Insert(Index:Integer; Item:TObject);
begin
  if Index=FCount then begin Add(Item); Exit; end;
  GetItem(Index);
  Add(nil);
  Move(FItems[Index],FItems[Index+1],(FCount-1-Index)*SizeOf(Pointer));
  FItems[Index]:=Item;
end;
function TNodeChildren.Extract(Item:TObject):TObject;
var I:Integer;
begin
  I:=IndexOf(Item); if I<0 then Exit(nil);
  Result:=FItems[I]; Dec(FCount);
  if I<FCount then Move(FItems[I+1],FItems[I],(FCount-I)*SizeOf(Pointer));
  FItems[FCount]:=nil;
end;
function TNodeChildren.Take(Index:Integer):TObject;
begin
  Result:=GetItem(Index); FItems[Index]:=nil;
end;
function TNodeChildren.SplitOff(First:Integer):TNodeChildren;
begin
  if (First<0) or (First>FCount) then GetItem(First);
  Result.FCount:=FCount-First; Result.FBorrowed:=FBorrowed;
  if First=0 then begin Result.FItems:=FItems; FItems:=nil; end
  else Result.FItems:=Copy(FItems,First,Result.FCount);
  FCount:=First;
end;
function TNodeChildren.Transfer(Index:Integer; var Destination:TNodeChildren):TObject;
begin
  Result:=GetItem(Index); Destination.Add(Result); FItems[Index]:=nil;
end;
function TNodeChildren.IndexOf(Item:TObject):Integer;
begin
  for Result:=0 to FCount-1 do if FItems[Result]=Item then Exit;
  Result:=-1;
end;
function TNodeChildren.Last:TObject;
begin if FCount=0 then Result:=nil else Result:=FItems[FCount-1]; end;
function TNodeChildren.AllocatedBytes:Int64;
begin
  Result:=0;
  if FItems<>nil then Result:=(Int64(Length(FItems))+2)*SizeOf(Pointer);
end;
procedure TNodeChildren.SetOwnsObjects(Value:Boolean);
begin FBorrowed:=not Value; end;
procedure TNodeChildren.Clear;
var I:Integer;
begin
  if not FBorrowed then for I:=0 to FCount-1 do FItems[I].Free;
  FItems:=nil; FCount:=0;
end;
constructor TMathNode.Create(AKind:TMathKind; const AText:string);
begin Kind:=AKind; Text:=AText; DefinitionArgument:=-1; DiagramField:=-1; PreviewChars:=-1; end;
destructor TMathNode.Destroy;
begin SourcePreview.Free; Children.Clear; inherited Destroy; end;
function TMathNode.Add(N:TMathNode):TMathNode;
begin
  if N=Self then raise EArgumentException.Create('A math node cannot contain itself');
  N.Parent:=Self; Children.Add(N); Result:=N;
end;
procedure TMathNode.AdoptChildren(FromNode:TMathNode; First:Integer);
var I:Integer;
begin
  if (Self=FromNode) or (Children.Count<>0) then raise EListError.Create('Expected an empty parent');
  Children:=FromNode.Children.SplitOff(First);
  for I:=0 to Children.Count-1 do TMathNode(Children[I]).Parent:=Self;
end;
procedure TMathNode.ReplaceChild(Index:Integer; N:TMathNode);
var Previous:TObject;
begin
  if N=Self then raise EArgumentException.Create('A math node cannot contain itself');
  Previous:=Children[Index]; if Previous=N then Exit;
  N.Parent:=Self; Children.FItems[Index]:=N;
  if not Children.FBorrowed then Previous.Free;
end;
function TMathNode.SourceStart:Integer;
begin Result:=MathSourceOffset(Self)-Length(Prefix); end;
function TMathNode.BodyLength:Integer;
begin Result:=MathSourceLength(Self)-Length(Prefix)-Length(Suffix); end;
function TMathNode.BodySource(const Source:string):string;
begin Result:=Copy(Source,MathSourceOffset(Self)+1,BodyLength); end;
function TMathNode.TeX:string;
var I:Integer;
begin
  Result:=Prefix;
  if Kind in MathTextKinds then Result:=Result+Text;
  for I:=0 to Children.Count-1 do Result:=Result+TMathNode(Children[I]).TeX;
  Result:=Result+Suffix;
end;
function TMathNode.MatchesSource(const Source:string; First,After:Integer):Boolean;
  function Consume(const Value:string):Boolean;
  begin
    if Value='' then Exit(True);
    Result:=(Length(Value)<=After-First) and CompareMem(@Source[First+1],Pointer(Value),Length(Value));
    Inc(First,Length(Value));
  end;
  function Match(Node:TMathNode):Boolean;
  var I:Integer;
  begin
    if not Consume(Node.Prefix) or ((Node.Kind in MathTextKinds) and not Consume(Node.Text)) then Exit(False);
    for I:=0 to Node.Children.Count-1 do if not Match(TMathNode(Node.Children[I])) then Exit(False);
    Result:=Consume(Node.Suffix);
  end;
begin
  if After=-1 then After:=Length(Source);
  Result:=(First>=0) and (First<=After) and (After<=Length(Source)) and Match(Self) and (First=After);
end;
function TMathNode.RowBreak:Boolean;
begin Result:=(Kind=mkRaw) and (Length(Text)>=2) and (Text[1]='\') and (Text[2]='\'); end;
function TMathNode.GridSeparator:Boolean;
begin Result:=(Kind=mkRaw) and ((Text='&') or RowBreak); end;
function TMathNode.Intertext:Boolean;
begin Result:=(Kind=mkCommand) and ((Text='\intertext') or (Text='\shortintertext')); end;
function TMathNode.DisplayBreak:Boolean;
begin Result:=(Kind=mkRaw) and (Copy(Text,1,Length('\displaybreak'))='\displaybreak'); end;
function TMathNode.HasDefinitionFields:Boolean;
begin Result:=(Kind=mkDefinition) and (Children.Count=2); end;
function TMathNode.EquationMark:Boolean;
begin
  Result:=((Kind=mkCommand) and ((Text='\tag') or (Text='\tag*') or (Text='\label'))) or
    ((Kind=mkRaw) and ((Text='\notag') or (Text='\nonumber') or DisplayBreak));
end;
function MathEnvironmentName(Node:TMathNode):string;
var P:Integer; Source:string;
begin
  Result:=''; if Node=nil then Exit;
  Source:=Node.Prefix;
  if (Source='') and (Node.Kind in [mkUnknownCommand,mkDiagram]) then Source:=Node.TeX;
  P:=1; SkipTeXSpace(Source,P);
  if ReadTeXCommand(Source,P)='begin' then Result:=ReadTeXGroup(Source,P,'{','}');
  if (Result='') and (Node.Kind=mkDiagram) and (Copy(TrimLeft(Source),1,9)='\xymatrix') then Result:='xymatrix';
end;
function ParameterNode(const Source:string; var Position:Integer; Limit:Integer;
  const Arg:TDocumentParameter; out Span:TArgumentRange; Literal:Boolean):TMathNode;
var Present:Boolean; Field:TDelimitedArgument;
begin
  Present:=ReadParameterRange(Source,Position,Limit,Arg,Span,Literal);
  if Arg.Kind in FlagParameters then begin
    Result:=TMathNode.Create(mkRaw); Result.Hidden:=True;
    if Present then begin Result.Text:=Copy(Source,Position,Span.Finish-Position); Position:=Span.Finish; end;
    Exit;
  end;
  if not Present and (Arg.Kind in ['p','r']) then Exit(nil);
  if (Arg.Kind in OptionalParameters) or not Present then begin
    Field:=TDelimitedArgument.Create(mkOptional,ParameterDefault(Arg));
    Field.Opening:=Arg.Opening; Field.Closing:=Arg.Closing;
    Field.OptionalDefault:=Arg.Kind in ['O','D','E'];
    if Arg.Kind in ScriptParameters then begin
      Field.Number:=Arg.Number; Field.Opening:=Arg.Opening+'{'; Field.Closing:='}';
    end;
    if Present then Field.Leading:=Span.Opening-Position;
    Result:=Field;
  end else Result:=TMathNode.Create(mkGroup);
  if Present then begin
    Result.Prefix:=Copy(Source,Position,Span.First-Position);
    Result.Suffix:=Copy(Source,Span.After,Span.Finish-Span.After);
    Position:=Span.Finish;
  end;
end;
function DefinitionNode(const Source:string):TMathNode;
var Definition:TCommandDefinition; Field,DefaultField:TMathNode; I,Previous:Integer;
begin
  Result:=TMathNode.Create(mkDefinition);
  if not ReadCommandDefinition(Source,Definition) then begin Result.Add(TMathNode.Create(mkProse,Source)); Exit; end;
  Result.Text:=Definition.Parameters;
  Field:=Result.Add(TMathNode.Create(mkProse,Definition.Name)); Field.Prefix:=Copy(Source,1,Definition.NameStart);
  Previous:=Definition.NameEnd;
  for I:=0 to High(Definition.Arguments) do if Definition.Arguments[I].DefaultStart>=0 then begin
    DefaultField:=Field.Add(TMathNode.Create(mkProse,Definition.Arguments[I].DefaultValue));
    DefaultField.DefinitionArgument:=I;
    DefaultField.Prefix:=Copy(Source,Previous+1,Definition.Arguments[I].DefaultStart-Previous);
    Previous:=Definition.Arguments[I].DefaultEnd;
  end;
  Field.Suffix:=Copy(Source,Previous+1,Definition.BodyStart-Previous);
  Field:=Result.Add(TMathNode.Create(mkProse,Definition.Body)); Field.Suffix:=Copy(Source,Definition.BodyEnd+1,MaxInt);
end;
function SymbolDisplay(const Command:string):string;
var I:Integer;
begin
  for I:=Low(Commands) to High(Commands) do if Commands[I]=Command then Exit(Symbols[I]);
  case Command of
    'lVert','rVert','Vert','|':Result:='‖';
    'lvert','rvert','vert':Result:='|';
    'omicron':Result:='ο';
    'notin':Result:='∉';
    'ne':Result:='≠';
    'cdots':Result:='⋯';
    'ldots':Result:='…';
    'vdots':Result:='⋮';
    'ddots':Result:='⋱';
    'mapsto':Result:='↦';
    'hbar':Result:='ℏ';
    'iint':Result:='∬';
    'iiint':Result:='∭';
    'oint':Result:='∮';
    else if IsNamedMathOperator(Command) then Result:=Command
    else Result:=TeXSymbolText(Command);
  end;
end;
function IsNamedMathOperator(const Command:string):Boolean;
var Name:string;
begin
  Name:=Command; if Copy(Name,1,1)='\' then Delete(Name,1,1);
  case Name of
    'sin','cos','tan','cot','sec','csc','arcsin','arccos','arctan','sinh','cosh','tanh','coth',
    'log','ln','lg','exp','lim','limsup','liminf','max','min','sup','inf','det','dim','ker','gcd','hom','arg','deg','Pr':Result:=True;
    else Result:=False;
  end;
end;
function MathOperatorHasLimits(const Command:string):Boolean;
begin
  { amsopn's qopname m operators use display limits; o operators use sides. }
  case Command of
    '\det','\gcd','\inf','\lim','\liminf','\limsup','\max','\min','\Pr','\sup',
    '\injlim','\projlim','\operatorname*','\mathop':Result:=True;
    else Result:=False;
  end;
end;
function TextToTeX(const Value:string):string;
var I:Integer;
begin
  Result:=Value;
  for I:=Low(Commands) to High(Commands) do
    Result:=StringReplace(Result,Symbols[I],'\'+Commands[I]+' ',[rfReplaceAll]);
end;
function MathSourceOffset(N:TMathNode):Integer;
var P:TMathNode; I:Integer;
begin
  if (ActiveSourceStamp<>0) and (N.SourceStamp=ActiveSourceStamp) then Exit(N.SourceOffset);
  Result:=Length(N.Prefix); P:=N.Parent;
  if P=nil then Exit;
  Inc(Result,MathSourceOffset(P));
  if P.Kind in MathTextKinds then Inc(Result,Length(P.Text));
  for I:=0 to P.Children.Count-1 do
  begin if P.Children[I]=N then Break; Inc(Result,MathSourceLength(TMathNode(P.Children[I]))); end;
end;
function MathSourceLength(N:TMathNode):Integer;
var I:Integer;
begin
  if (ActiveSourceStamp<>0) and (N.SourceStamp=ActiveSourceStamp) then Exit(N.SourceLength);
  Result:=Length(N.Prefix)+Length(N.Suffix);
  if N.Kind in MathTextKinds then Inc(Result,Length(N.Text));
  for I:=0 to N.Children.Count-1 do Inc(Result,MathSourceLength(TMathNode(N.Children[I])));
end;
function ScriptBoundaryEnd(Root:TMathNode; Offset:Integer; IncludeBase:Boolean):Integer;
var SourceIndex:TMathSourceIndex;
  function Script(Node:TMathNode):Boolean;
  begin Result:=(Node.Kind=mkGroup) and (Node.Prefix<>'') and (Node.Prefix[1] in ['^','_']); end;
  function Find(Node:TMathNode):Integer;
  var I,J,First,Last,Start,Finish:Integer; N:TMathNode; Boundary:Boolean;
  begin
    Result:=Offset; Start:=Node.SourceStart;
    if (Offset<Start) or (Offset>Start+MathSourceLength(Node)) then Exit;
    I:=0;
    while I<Node.Children.Count do begin
      N:=TMathNode(Node.Children[I]);
      if Script(N) then begin
        First:=I; Last:=I; Boundary:=False;
        while Last+1<Node.Children.Count do begin
          N:=TMathNode(Node.Children[Last+1]);
          if Script(N) or ((N.Kind=mkText) and (Trim(N.Text)='')) then Inc(Last) else Break;
        end;
        for J:=First to Last do begin
          N:=TMathNode(Node.Children[J]); if not Script(N) then Continue;
          Start:=N.SourceStart; Finish:=Start+MathSourceLength(N);
          if (Offset=Start) and ((J>First) or IncludeBase) then Boundary:=True;
        end;
        if Boundary then Exit(Finish); I:=Last;
      end;
      Inc(I);
    end;
    for I:=0 to Node.Children.Count-1 do begin Result:=Find(TMathNode(Node.Children[I])); if Result<>Offset then Exit; end;
  end;
begin
  Result:=Offset; if Root=nil then Exit;
  SourceIndex:=TMathSourceIndex.Create(Root);
  try Result:=Find(Root); finally SourceIndex.Free; end;
end;
constructor TMathSourceIndex.Create(Root:TMathNode);
  function Index(Node:TMathNode; Offset:Integer):Integer;
  var I,ChildOffset:Integer; Child:TMathNode;
  begin
    Node.SourceOffset:=Offset+Length(Node.Prefix); Result:=Length(Node.Prefix);
    if Node.Kind in MathTextKinds then Inc(Result,Length(Node.Text));
    for I:=0 to Node.Children.Count-1 do begin
      Child:=TMathNode(Node.Children[I]); ChildOffset:=Offset+Result;
      { Layout groups borrow fields from their original source tree. Keep
        those fields' source positions when indexing the temporary group. }
      if Child.Parent<>Node then ChildOffset:=Child.SourceStart;
      Inc(Result,Index(Child,ChildOffset));
    end;
    Inc(Result,Length(Node.Suffix)); Node.SourceLength:=Result; Node.SourceStamp:=ActiveSourceStamp;
  end;
var Offset:Integer;
begin
  inherited Create; Previous:=ActiveSourceStamp;
  Offset:=Root.SourceStart;
  Inc(NextSourceStamp); ActiveSourceStamp:=NextSourceStamp; Index(Root,Offset);
end;
class function TMathSourceIndex.ForRead(Root:TMathNode):TMathSourceIndex;
begin
  if (ActiveSourceStamp<>0) and (Root.SourceStamp=ActiveSourceStamp) then Exit(nil);
  Result:=TMathSourceIndex.Create(Root);
end;
destructor TMathSourceIndex.Destroy;
begin ActiveSourceStamp:=Previous; inherited Destroy; end;
procedure ClassifyMathSlots(Row:TMathNode);
var I,First,J:Integer; Child:TMathNode; Empty:Boolean; Role:TMathSlot;
begin
  { Classify all cells together. A caret stop beside a command is distinct
    from an editable placeholder in an otherwise empty cell. }
  First:=0; Empty:=True;
  for I:=0 to Row.Children.Count do begin
    if I<Row.Children.Count then begin
      Child:=TMathNode(Row.Children[I]);
      if Child.Kind=mkText then begin
        if Trim(Child.Text)='' then Child.Slot:=msCaret else Empty:=False;
        Continue;
      end;
      if not Child.GridSeparator then begin
        if not Child.EquationMark then Empty:=False;
        Continue;
      end;
    end;
    if Empty then begin
      Role:=msEmptyCell;
      if (First>0) and (I=Row.Children.Count) and (TMathNode(Row.Children[First-1]).Text<>'&') then
        Role:=msTrailingRow;
      for J:=First to I-1 do TMathNode(Row.Children[J]).Slot:=Role;
    end;
    Empty:=True; First:=I+1;
  end;
end;
function IsEmptyMathArgument(Node:TMathNode):Boolean;
begin
  Result:=False;
  if (Node=nil) or (Node.Kind<>mkText) or (Trim(Node.Text)<>'') or
     (Node.Parent=nil) or (Node.Parent.Kind<>mkRow) then Exit;
  if Node.Slot=msUnchecked then ClassifyMathSlots(Node.Parent);
  Result:=Node.Slot in [msEmptyCell,msTrailingRow];
end;
function HasEmptyMathArgument(Node:TMathNode):Boolean;
var I:Integer;
begin
  if IsEmptyMathArgument(Node) then Exit(True);
  for I:=0 to Node.Children.Count-1 do
    if HasEmptyMathArgument(TMathNode(Node.Children[I])) then Exit(True);
  Result:=False;
end;
function TMathNode.FractionStart:Integer;
begin
  { The last two arguments are the editable numerator and denominator. }
  Result:=-1;
  if Kind in [mkFraction,mkBinomial] then begin
    if Children.Count=2 then Result:=0;
  end else if Kind=mkCommand then case Text of
    '\frac','\dfrac','\tfrac','\binom','\dbinom','\tbinom':
      if Children.Count=2 then Result:=0;
    '\cfrac':if (Children.Count>=2) and
      (Children.Count=2+Ord(TMathNode(Children[0]).Kind=mkOptional)) then Result:=Children.Count-2;
    '\genfrac':if Children.Count=6 then Result:=4;
  end;
end;
function MathArgumentCount(const Command:string):Integer;
var Flags:TReferenceFlags;
begin
  if (Command='intertext') or (Command='shortintertext') or
     (Command='shoveleft') or (Command='shoveright') then Exit(1);
  if Command='genfrac' then Exit(6);
  if (Command='hspace') or (Command='hspace*') or (Command='mspace') then Exit(1);
  if SpaceKind(Command)<>skNone then Exit(0);
  if Command='mathchoice' then Exit(4);
  if Command='substack' then Exit(1);
  if Command='bmod' then Exit(0);
  if (Command='mod') or (Command='pmod') or (Command='pod') then Exit(1);
  Flags:=ReferenceFlags(Command);
  if Flags<>[] then Exit(1+Ord(rfRange in Flags));
  Result:=-1;
  if IsExtensibleMathArrow(Command) or (Command='reallywidehat') then Exit(1);
  if (Command='xrightarrow') or (Command='xleftarrow') or
     (Command='overrightarrow') or (Command='overleftarrow') or (Command='overleftrightarrow') or
     (Command='underrightarrow') or (Command='underleftarrow') or (Command='underleftrightarrow') then Exit(1);
  if (Command='longrightarrow') or (Command='longleftarrow') or (Command='longleftrightarrow') or
     (Command='Longrightarrow') or (Command='Longleftarrow') or (Command='Longleftrightarrow') or
     (Command='mapsto') or (Command='longmapsto') or (Command='hookrightarrow') or (Command='hookleftarrow') or
     (Command='iff') or (Command='implies') or (Command='impliedby') then Exit(0);
  if (SymbolDisplay(Command)<>'') or (Command='rm') or (Command='sf') or
     (Command='tt') or (Command='bf') or (Command='it') then Exit(0);
  if (Command='frac') or (Command='dfrac') or (Command='tfrac') or (Command='cfrac') or
     (Command='binom') or (Command='dbinom') or (Command='tbinom') or
     (Command='overset') or (Command='underset') or (Command='stackrel') then Exit(2);
  if (Command='ensuremath') or (Command='boxed') or (Command='sqrt') or (Command='hat') or (Command='bar') or (Command='vec') or
     IsTextFormat(Command) or
     (Command='mathord') or (Command='mathop') or (Command='mathbin') or (Command='mathrel') or
     (Command='mathopen') or (Command='mathclose') or (Command='mathpunct') or (Command='mathinner') or
     (Command='overline') or (Command='widehat') or
     (Command='widetilde') or (Command='dot') or (Command='ddot') or
     (Command='overbrace') or (Command='underbrace') or (Command='mathrm') or
     (Command='boldsymbol') or (Command='bm') or (Command='mathbf') or (Command='mathit') or (Command='mathsf') or
     (Command='mathbb') or (Command='mathcal') or (Command='mathfrak') or
     (Command='mathtt') or (Command='mathscr') or (Command='tilde') or (Command='breve') or (Command='check') or (Command='acute') or (Command='grave') or (Command='ref') or (Command='eqref') or (Command='autoref') or (Command='text') or (Command='operatorname') or (Command='label') or (Command='tag') then Exit(1);
end;
function IsInlineFormula(Node:TMathNode):Boolean;
begin
  Result:=(Node.Kind=mkFormula) and ((Node.Prefix='') or (Node.Prefix='$') or
    (Node.Prefix='\(') or (Copy(Node.Prefix,1,11)='\ensuremath') or
    (MathEnvironmentName(Node)='math'));
end;
function FixedRight(const Command:string):string;
begin
  case Command of
    'lvert','lVert','langle','lbrace','lbrack','lfloor','lceil':
      Result:='\r'+Copy(Command,2,MaxInt);
    else Result:='';
  end;
end;
function MatchingRight(const Left:string):string;
var Token:string; Stretch:Boolean;
begin
  Token:=Trim(Left); Stretch:=Copy(Token,1,5)='\left';
  if Stretch then Delete(Token,1,5);
  Result:='';
  if (Token<>'') and (Token[1]='\') then Result:=FixedRight(Copy(Token,2,MaxInt));
  if not Stretch then Exit;
  case Token of
    '(':Result:=')';
    '[':Result:=']';
    '\{':Result:='\}';
    '|','\|':Result:=Token;
  end;
  if Result<>'' then Result:='\right'+Result;
end;
function IsDelimiterGroup(Node:TMathNode):Boolean;
begin
  Result:=(Node<>nil) and (Node.Kind=mkGroup) and (Node.Prefix<>'') and (Node.Prefix[1]='\') and
    ((Copy(Node.Prefix,1,5)='\left') or (MatchingRight(Node.Prefix)<>''));
end;
function IsStandaloneMathGroup(Node:TMathNode):Boolean;
begin
  Result:=(Node<>nil) and (Node.Kind=mkGroup) and (Node.Prefix='{') and
    (Node.Parent<>nil) and (Node.Parent.Kind=mkRow);
end;
function HasStandaloneMathGroup(Node:TMathNode):Boolean;
var I:Integer;
begin
  if IsStandaloneMathGroup(Node) then Exit(True);
  for I:=0 to Node.Children.Count-1 do
    if HasStandaloneMathGroup(TMathNode(Node.Children[I])) then Exit(True);
  Result:=False;
end;
function MathTemplate(Kind:TMathKind):string;
begin
  case Kind of
    mkFraction: Result:='\frac{}{}'; mkRoot: Result:='\sqrt{}';
    mkSup: Result:='{}^{}'; mkSub: Result:='{}_{}';
    mkIndexedRoot: Result:='\sqrt[3]{}';
    mkMatrix: Result:='\begin{pmatrix}a & b \\ c & d\end{pmatrix}';
    mkCases: Result:='\begin{cases}x & x\geq 0 \\ -x & x<0\end{cases}';
    mkAligned: Result:='\begin{aligned}a &= b \\ c &= d\end{aligned}';
    mkAccent: Result:='\hat{}'; mkBinomial: Result:='\binom{n}{k}';
    else Result:='';
  end;
end;
type
  TMathParser = class
    Source:string;
    Unclosed:TUnclosedTests;
    P,Depth,DisplayDepth:Integer;
    Tolerant,Closed,RestrictedText:Boolean;
    Macros:TMacroRegistry;
    TextParser:TMathTextParser;
    Scopes:TList;
    function Row(const Stop:string; TextCases:Boolean=False):TMathNode;
    function TextField(const Value:string; TextMode:Boolean):TMathNode;
    function CaseText:TMathNode;
    function SliceRow(First,After:Integer; Scoped:Boolean=False):TMathNode;
    function Atom(PairDelimiters:Boolean=True):TMathNode;
    function Delimiter:string;
    function Infix(const Cmd:string; First:Integer):TMathNode;
    function NestedAtom:TMathNode;
    function Group(OpenChar,CloseChar:Char):TMathNode;
    function ScopedRow(const Stop:string):TMathNode;
    function ScopedGroup(const Prefix,Stop:string):TMathNode;
    function ArgumentGroup(Literal,TextMode:Boolean):TMathNode;
  end;
function TMathParser.TextField(const Value:string; TextMode:Boolean):TMathNode;
begin
  Result:=TMathNode.Create(mkGroup);
  try
    Result.TextMode:=TextMode;
    if TextMode and Assigned(TextParser) then begin
      { Text boxes can reenter the math parser through an inner $...$.
        Bound the whole callback chain, including its fresh parser objects. }
      if TextParserDepth>=32 then raise Exception.Create('Text/math nesting is too deep.');
      Inc(TextParserDepth);
      try Result.Add(TextParser(Value,Macros)); finally Dec(TextParserDepth); end;
    end else Result.Add(TMathNode.Create(mkText,Value));
  except Result.Free; raise; end;
end;
function TMathParser.ArgumentGroup(Literal,TextMode:Boolean):TMathNode;
var Value:string; Complete:Boolean;
begin
  TextMode:=TextMode and Assigned(TextParser);
  if not Literal and not TextMode then Exit(Group('{','}'));
  Value:=ReadTeXGroup(Source,P,'{','}',True,@Complete);
  Result:=TextField(Value,TextMode); Result.Prefix:='{';
  if Complete then Result.Suffix:='}';
end;
function TMathParser.CaseText:TMathNode;
var Start,A,Q:Integer; Cmd,Env:string;
begin
  { The second column of the starred mathtools cases is in text mode.
    Inner groups and environments own their alignment tabs and breaks. }
  Start:=P; SkipTeXSpace(Source,P); A:=P;
  while P<=Length(Source) do case Source[P] of
    '&','}':Break;
    '{':ReadTeXGroup(Source,P,'{','}');
    '%':P:=TeXLineEnd(Source,P);
    '\':begin
      Q:=P; Cmd:=ReadTeXCommand(Source,Q);
      if (Cmd='\') or (Cmd='end') then Break;
      if Cmd='begin' then begin
        Env:=ReadTeXGroup(Source,Q,'{','}');
        Q:=EnvironmentEnd(Source,P,Env);
        if Q<=Length(Source) then begin ReadTeXCommand(Source,Q); ReadTeXGroup(Source,Q,'{','}'); end;
      end;
      P:=Q;
    end;
    else Inc(P);
  end;
  Result:=TextField(Copy(Source,A,P-A),True); Result.Prefix:=Copy(Source,Start,A-Start);
end;
function TMathParser.Group(OpenChar,CloseChar:Char):TMathNode;
begin
  Inc(P); Result:=ScopedGroup(OpenChar,CloseChar); if OpenChar='[' then Result.Kind:=mkOptional;
end;
function TMathParser.ScopedGroup(const Prefix,Stop:string):TMathNode;
begin
  Result:=TMathNode.Create(mkGroup); Result.Prefix:=Prefix;
  try Result.Add(ScopedRow(Stop)); if Closed then Result.Suffix:=Stop;
  except Result.Free; raise; end;
end;
function TMathParser.ScopedRow(const Stop:string):TMathNode;
var Outer:TMacroRegistry;
begin
  if Scopes=nil then Exit(Row(Stop));
  Outer:=Macros; Macros:=Outer.Clone; Scopes.Add(Macros);
  try
    Result:=Row(Stop);
  finally
    Scopes.Delete(Scopes.Count-1); Macros.Free; Macros:=Outer;
  end;
end;
function TMathParser.SliceRow(First,After:Integer; Scoped:Boolean):TMathNode;
var OuterSource:string; WasClosed:Boolean; Previous:Integer; OuterTests:TUnclosedTests;
begin
  OuterTests:=Unclosed; Unclosed:=nil;
  OuterSource:=Source; WasClosed:=Closed; Previous:=P;
  Source:=Copy(OuterSource,First,After-First); P:=1;
  try
    try
      if Scoped then Result:=ScopedRow('') else Result:=Row('');
    except on E:Exception do begin
      if Scoped and not Tolerant then raise;
      Result:=TMathNode.Create(mkText,Source);
    end; end;
  finally
    Source:=OuterSource; Closed:=WasClosed; P:=Previous; Unclosed:=OuterTests;
  end;
end;
function TMathParser.NestedAtom:TMathNode;
begin
  { Braced arguments pass through Row. A script or a chain such as
    \sqrt\sqrt x may recurse directly from one atom to the next. }
  if Depth>=128 then raise Exception.Create('Formula nesting is too deep.');
  Inc(Depth);
  try Result:=Atom(False); finally Dec(Depth); end;
end;
function EndsToken(const Source,Token:string; After:Integer):Boolean; inline;
begin
  Result:=(After>Length(Source)) or not (Token[Length(Token)] in ['a'..'z','A'..'Z']) or
    not (Source[After] in ['a'..'z','A'..'Z','@']);
end;

function TMathParser.Delimiter:string;
var A:Integer;
begin
  SkipTeXSpace(Source,P); A:=P;
  if (P<=Length(Source)) and not (Source[P] in ['}','{','&']) then
    if Source[P]='\' then ReadTeXCommand(Source,P)
    else begin
      Inc(P);
      while (P<=Length(Source)) and ((Ord(Source[P]) and $C0)=$80) do Inc(P);
    end;
  Result:=Copy(Source,A,P-A);
end;
function TMathParser.Infix(const Cmd:string; First:Integer):TMathNode;
var N:TInfixFraction; Q:Integer; Amount:TTeXQuantity; Context:TLengthContext;
begin
  N:=TInfixFraction.Create(mkFraction,'\'+Cmd);
  try
    case Cmd of
      'choose':begin N.Opening:='('; N.Closing:=')'; end;
      'brace':begin N.Opening:='\{'; N.Closing:='\}'; end;
      'brack':begin N.Opening:='['; N.Closing:=']'; end;
      'overwithdelims','atopwithdelims','abovewithdelims':begin
        N.Opening:=Delimiter; N.Closing:=Delimiter;
      end;
    end;
    case Cmd of
      'choose','brace','brack','atop','atopwithdelims':N.Thickness:='0pt';
      'above','abovewithdelims':begin
        if Macros<>nil then Context:=Macros.Lengths else Context:=FontLengths(10);
        Q:=P;
        if ReadTeXQuantity(Source,Q,Context,qDimension,Amount,[loExpression]) then begin
          N.Thickness:=Trim(Copy(Source,P,Q-P)); P:=Q;
        end;
      end;
    end;
    SkipTeXSpace(Source,P);
    N.Add(TMathNode.Create(mkGroup));
    N.Add(TMathNode.Create(mkGroup)).Prefix:=Copy(Source,First,P-First);
    Result:=N;
  except N.Free; raise; end;
end;
function TMathParser.Atom(PairDelimiters:Boolean):TMathNode;
var A,Q,Count,I,Slot,NativeCount,First,After:Integer; Cmd,Env,Header,Family,Engine,Overlay,Role:string; Info:TMacroInfo; N:TMathNode; Known,NativeArrow,Literal,Complete:Boolean;
    Param:TDocumentParameter; Span:TArgumentRange; Seen:TTeXArgumentSet;
    Space:THorizontalSpace; Mode:TTeXConditionalMode; InText:Boolean;
begin
  if P>Length(Source) then Exit(TMathNode.Create(mkText));
  if Source[P]='{' then Exit(Group('{','}'));
  if Source[P]='\' then
  begin
    A:=P; Q:=P;
    Engine:='pdflatex'; if Macros<>nil then Engine:=Macros.Engine;
    if RestrictedText then Mode:=cmRestrictedText
    else if Depth=DisplayDepth then Mode:=cmDisplayMath else Mode:=cmMath;
    if ReadEngineConditional(Source,Engine,Q,First,After,Macros,Mode,@Unclosed) then begin
      { A selected branch is part of the current list, unlike a math group. }
      if Mode=cmDisplayMath then Inc(DisplayDepth);
      try Result:=SliceRow(First,After); finally if Mode=cmDisplayMath then Dec(DisplayDepth); end;
      P:=Q;
      Result.Prefix:=Copy(Source,A,First-A); Result.Suffix:=Copy(Source,After,Q-After);
      Exit;
    end;
    if ReadTeXDeclaration(Source,Q,Macros) then begin
      Result:=DefinitionNode(Copy(Source,P,Q-P)); P:=Q;
      if Macros<>nil then Macros.ApplyDefinition(Result.TeX,Scopes);
      Exit;
    end;
    Result:=RegisterOutputNode(Source,P,Length(Source)+1,Macros,mkCommand);
    if Result<>nil then Exit;
    A:=P; Cmd:=ReadBodyCommand(Source,P);
    Result:=InlineLiteralNode(Source,Cmd,A,P,Length(Source));
    if Result<>nil then Exit;
    if PairDelimiters then case Cmd of
      'over','atop','above','choose','brack','brace',
      'overwithdelims','atopwithdelims','abovewithdelims':Exit(Infix(Cmd,A));
    end;
    if (Cmd='kern') or (Cmd='mkern') or (Cmd='hskip') or (Cmd='mskip') then begin
      Info:=nil; if Macros<>nil then Info:=Macros.Find(Cmd);
      if UsesStandardDefinition(Info) and
         ReadSpacePrimitive(Source,Cmd,P,Space,Engine,RegistryLengths(Macros)) then Exit(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
    end;
    if Cmd='begingroup' then Exit(ScopedGroup(Copy(Source,A,P-A),'\endgroup'));
    if (Macros<>nil) and Macros.Presentation and BeamerCommand(Cmd) then begin
      Role:=Cmd;
      if (Cmd='onslide') and (Copy(Source,P,1)='*') then begin Inc(P); Role:='only'; end
      else if (Cmd='onslide') and (Copy(Source,P,1)='+') then begin Inc(P); Role:='visible'; end;
      Overlay:=ReadBeamerOverlay(Source,P);
      if Cmd='pause' then ReadTeXGroup(Source,P,'[',']');
      Result:=TMathNode.Create(mkGroup,'@beamer:'+Role); Result.Prefix:=Copy(Source,A,P-A);
      Count:=1; if Cmd='alt' then Count:=2 else if Cmd='temporal' then Count:=3 else if Cmd='pause' then Count:=0;
      try
        for I:=1 to Count do begin
          Q:=P; SkipTeXSpace(Source,Q); if Q>Length(Source) then Break;
          if (Cmd='onslide') and (Source[Q]<>'{') then Break;
          Header:=Copy(Source,P,Q-P); P:=Q; N:=NestedAtom(); N.Prefix:=Header+N.Prefix;
          if (N.Kind=mkGroup) and (N.Text='') then N.Text:='@beamer:argument'; Result.Add(N);
        end;
        if (Overlay='') and (Copy(Source,P,1)='<') then begin
          Q:=P; ReadBeamerOverlay(Source,P); Result.Suffix:=Copy(Source,Q,P-Q);
        end;
      except Result.Free; raise; end;
      Exit;
    end;
    if (Cmd='protect') or (Cmd='relax') then begin
      while (P<=Length(Source)) and (Source[P] in [' ',#9,#10,#13]) do Inc(P);
      Result:=TMathNode.Create(mkRaw,Copy(Source,A,P-A)); Result.Hidden:=True; Exit;
    end;
    if (Cmd='xymatrix') or (Copy(Cmd,1,9)='xymatrix@') then begin
      Q:=P; while (Q<=Length(Source)) and not (Source[Q] in ['{',#10,#13]) do Inc(Q);
      if Copy(Source,Q,1)='{' then begin ReadTeXGroup(Source,Q,'{','}'); P:=Q; end;
      Exit(SourceCommand(Copy(Source,A,P-A)));
    end;
    if Cmd='begin' then
    begin
      Env:=ReadTeXGroup(Source,P,'{','}',False,@Complete);
      if (Trim(Env)='') or not Complete then begin
        if not Tolerant then raise Exception.Create('An environment needs a name.');
        Exit(SourceCommand(Copy(Source,A,P-A)));
      end;
      if (MathGridKind(Env)=mgNone) and (EquationKind(Env)=ekNone) then begin
        P:=EnvironmentEnd(Source,A,Env);
        if P<=Length(Source) then begin ReadTeXCommand(Source,P); ReadTeXGroup(Source,P,'{','}'); end;
        Exit(SourceCommand(Copy(Source,A,P-A)));
      end;
      if (Env='array') or (Env='alignedat') or (Env='aligned') or (Env='gathered') or
         ((MathGridKind(Env) in [mgMatrix,mgSmallMatrix]) and EndsStr('*',Env)) then begin
        SkipTeXSpace(Source,P);
        if (P<=Length(Source)) and (Source[P]='[') then ReadTeXGroup(Source,P,'[',']');
      end;
      if (MathGridKind(Env) in [mgArray,mgSubarray]) or HasAlignmentCount(Env) then
        ReadTeXGroup(Source,P,'{','}');
      Header:=Copy(Source,A,P-A);
      Result:=TMathNode.Create(mkEnvironment,Env); Result.Prefix:=Header; Result.Suffix:='\end{'+Env+'}';
      try
        Result.Add(Row(Result.Suffix,(MathGridKind(Env)=mgCases) and EndsStr('*',Env)));
        if not Closed then Result.Suffix:='';
      except Result.Free; raise; end;
      Exit;
    end;
    { An unbraced argument such as \mathopen\lvert takes a single token. }
    if PairDelimiters and (Cmd<>'') and (Cmd[1]='l') then Env:=FixedRight(Cmd) else Env:='';
    if Env<>'' then begin
      { Incomplete input and longer control words leave a standalone symbol. }
      Q:=PosEx(Env,Source,P);
      while (Q>0) and not EndsToken(Source,Env,Q+Length(Env)) do Q:=PosEx(Env,Source,Q+Length(Env));
      if Q>0 then begin
        SkipTeXSpace(Source,P);
        Result:=TMathNode.Create(mkGroup); Result.Prefix:=Copy(Source,A,P-A);
        try Result.Add(Row(Env)); if Closed then begin
          Q:=P; SkipTeXSpace(Source,P); Result.Suffix:=Env+Copy(Source,Q,P-Q);
        end; except Result.Free; raise; end;
        Exit;
      end;
    end;
    if Cmd='left' then
    begin
      Delimiter; SkipTeXSpace(Source,P);
      Result:=TMathNode.Create(mkGroup); Result.Prefix:=Copy(Source,A,P-A);
      try
        Result.Add(Row('\right'));
        if Closed then
        begin
          A:=P-Length('\right'); Delimiter; SkipTeXSpace(Source,P);
          Result.Suffix:=Copy(Source,A,P-A);
        end;
      except Result.Free; raise; end;
      Exit;
    end;
    Result:=ReferenceNode(Source,Cmd,A,P,Length(Source),mkText);
    if Result<>nil then Exit;
    Result:=TMathNode.Create(mkCommand,Copy(Source,A,P-A));
    try
      { A delimiter modifier and its following token are indivisible. }
      if (Cmd='left') or (Cmd='right') or (Cmd='middle') or
         (Cmd='big') or (Cmd='Big') or (Cmd='bigg') or (Cmd='Bigg') or
         (Cmd='bigl') or (Cmd='bigr') or (Cmd='bigm') or (Cmd='Bigl') or (Cmd='Bigr') or (Cmd='Bigm') or
         (Cmd='biggl') or (Cmd='biggr') or (Cmd='biggm') or (Cmd='Biggl') or (Cmd='Biggr') or (Cmd='Biggm') then
      begin
        Delimiter; Result.Text:=Copy(Source,A,P-A); Result.Kind:=mkRaw; Exit;
      end;
      { Structural controls must stay outside instrumented math boxes. }
      if (Cmd='\') or (Cmd='displaybreak') then
      begin
        Q:=P; if (Cmd='\') and (Q<=Length(Source)) and (Source[Q]='*') then Inc(Q);
        SkipTeXSpace(Source,Q);
        if (Q<=Length(Source)) and (Source[Q]='[') then ReadTeXGroup(Source,Q,'[',']');
        Result.Text:=Result.Text+Copy(Source,P,Q-P); P:=Q; Result.Kind:=mkRaw; Exit;
      end;
      if (Cmd='left') or (Cmd='right') or (Cmd='middle') or
         (Cmd='limits') or (Cmd='nolimits') or (Cmd='displaylimits') or (Cmd='displaystyle') or
         (Cmd='textstyle') or (Cmd='scriptstyle') or (Cmd='scriptscriptstyle') or
         (Cmd='rm') or (Cmd='sf') or (Cmd='tt') or (Cmd='bf') or (Cmd='it') or
         (Cmd='notag') or (Cmd='nonumber') then
      begin Result.Kind:=mkRaw; Exit; end;
      if (P<=Length(Source)) and (Source[P]='*') and
         ((Cmd='operatorname') or (Cmd='tag')) then begin Result.Text:=Result.Text+'*'; Inc(P); end;
      Count:=-1; Info:=nil;
      if (Length(Cmd)=1) and not (Cmd[1] in ['a'..'z','A'..'Z']) then Count:=0;
      if ((Cmd='hspace') or IsResizeBox(Cmd)) and (Copy(Source,P,1)='*') then begin Cmd:=Cmd+'*'; Result.Text:=Result.Text+'*'; Inc(P); end;
      if Macros<>nil then Info:=Macros.Find(Cmd);
      if ((Cmd='cfrac') or (Cmd='genfrac')) and (Info<>nil) and (Info.PackageSource<>'') then Info:=nil;
      NativeArrow:=IsExtensibleMathArrow(Cmd) and ((Info=nil) or (Info.PackageSource<>'') or (Info.Body=''));
      Result.ListMode:=Mode; StartPreviewCommand(Result,Info,Source,P,Length(Source));
      if Info<>nil then Count:=Info.ArgCount;
      NativeCount:=MathArgumentCount(Cmd);
      if (NativeCount>=0) and ((Info=nil) or (Info.PackageSource<>'') or (Info.Body='')) then Count:=NativeCount;
      Known:=(NativeCount>=0) or ((Length(Cmd)=1) and not (Cmd[1] in ['a'..'z','A'..'Z'])) or
        IsKernelLogo(Cmd) or TeXSymbol('\'+Cmd,Family,Slot);
      if Known and (Count<0) then Count:=0;
      if Info<>nil then Known:=Known or Info.Expandable or (Info.GlyphFont<>'') or (Info.GlyphPlan<>'');
      if (Info<>nil) and Info.Undefined and (Info.PackageSource='') then begin Known:=False; Count:=0; end;
      I:=0;
      if (Info<>nil) and (Info.Signature<>'') then begin
        Count:=PackageArgumentCount(Info.PreviewAdapter,Source,P,Info.ArgCount);
        Seen:=[];
        for I:=1 to Count do begin
          ReadPreviewSeparator(Result,Info,I,Source,P,Length(Source));
          Param:=Info.InvocationParameter(I,Source,P,Length(Source),Seen);
          Q:=P; SkipTeXSpace(Source,Q); Header:=Copy(Source,P,Q-P);
          if Param.Kind in SpecialParameters then begin
            Literal:=PackageLiteralArgument(Info.PreviewAdapter,Info.PreviewName,I);
            N:=ParameterNode(Source,P,Length(Source),Param,Span,Literal);
            if N=nil then Break;
            try
              if N.Kind<>mkRaw then begin
                if Span.Finish=0 then N.Add(TMathNode.Create(mkText))
                else if Literal then N.Add(TMathNode.Create(mkText,Copy(Source,Span.First,Span.After-Span.First)))
                else N.Add(SliceRow(Span.First,Span.After,True));
              end;
            except N.Free; raise; end;
          end else if Copy(Source,Q,1)='{' then begin
            P:=Q; N:=ArgumentGroup(PackageLiteralArgument(Info.PreviewAdapter,Info.PreviewName,I),
              PackageTextBox(Info.PreviewAdapter) and PackageVisibleArgument(Info.PreviewAdapter,Info.PreviewName,I));
            N.Prefix:=Header+N.Prefix;
          end
          else if (Q<=Length(Source)) and not (Source[Q] in ['}','&','^','_']) then begin
            P:=Q;
            if (Info.PreviewAdapter='mathpalette') and (I=1) and (Source[P]='\') then begin
              ReadTeXCommand(Source,P); N:=TMathNode.Create(mkText,Copy(Source,Q,P-Q));
            end else N:=NestedAtom();
            N.Prefix:=Header+N.Prefix;
          end
          else Break;
          if Info.PreviewName<>'' then N.Hidden:=not PackageVisibleArgument(Info.PreviewAdapter,Info.PreviewName,I);
          Result.Add(N);
        end;
        FinishPreviewCommand(Result,Info,nil,Source,P,Length(Source));
        Exit;
      end;
      if (Cmd='sqrt') or (Cmd='cfrac') or NativeArrow or ((Info<>nil) and Info.OptionalFirst) then
      begin
        Q:=P; SkipTeXSpace(Source,Q);
        if (Q<=Length(Source)) and (Source[Q]='[') then
        begin
          Header:=Copy(Source,P,Q-P); P:=Q; N:=Group('[',']'); N.Prefix:=Header+N.Prefix;
          if (Info<>nil) and Info.OptionalFirst and (Cmd<>'sqrt') and
             not NativeArrow then begin
            N.Text:=Info.DefaultArgument; N.OptionalDefault:=True;
          end;
          Result.Add(N);
        end else if (Info<>nil) and Info.OptionalFirst and (Cmd<>'sqrt') and
          not NativeArrow then begin
          N:=TMathNode.Create(mkOptional,Info.DefaultArgument);
          N.OptionalDefault:=True; N.Add(TMathNode.Create(mkText)); Result.Add(N);
        end;
        if (Info<>nil) and Info.OptionalFirst and (Cmd<>'sqrt') and not NativeArrow then Dec(Count);
      end;
      while (Count<0) or (I<Count) do
      begin
        Q:=P; SkipTeXSpace(Source,Q); Header:=Copy(Source,P,Q-P);
        if (Q<=Length(Source)) and (Source[Q]='{') then
        begin
          P:=Q; InText:=RestrictedText;
          RestrictedText:=InText or (Cmd='text') or ((Cmd<>'underline') and IsTextFormat(Cmd));
          try N:=ArgumentGroup((Cmd='genfrac') and (I<4),(Cmd='intertext') or (Cmd='shortintertext'));
          finally RestrictedText:=InText; end;
          N.Prefix:=Header+N.Prefix; Result.Add(N); Inc(I);
        end
        else if (Count<0) and (Q<=Length(Source)) and (Source[Q]='[') then
        begin P:=Q; N:=Group('[',']'); N.Prefix:=Header+N.Prefix; Result.Add(N); end
        else if (Count>0) and (Q<=Length(Source)) and not (Source[Q] in ['}','&','^','_']) then
        begin P:=Q; N:=NestedAtom(); N.Prefix:=Header+N.Prefix; Result.Add(N); Inc(I); end
        else Break;
      end;
      if (Cmd='genfrac') or (Cmd='cfrac') then
        for I:=0 to Result.FractionStart-1 do TMathNode(Result.Children[I]).Hidden:=True;
      if (Cmd='hspace') or (Cmd='hspace*') or (Cmd='mspace') then begin
        Header:=Result.TeX; Result.Children.Clear; Result.Text:=Header;
      end;
      if IsLabelReference(Cmd) then
      begin Header:=Result.TeX; Result.Children.Clear; Result.Kind:=mkTextCommand; Result.Text:=Header; end;
      if ((Cmd='label') or (Cmd='tag')) and (Result.Children.Count>0) then
      begin
        N:=TMathNode(Result.Children[0]); Header:=N.TeX;
        Header:=Copy(Header,Length(N.Prefix)+1,Length(Header)-Length(N.Prefix)-Length(N.Suffix));
        N.Children.Clear; N.Add(TMathNode.Create(mkText,Header));
      end;
      if not Known then begin
        Header:=Copy(Source,A,P-A); Result.Children.Clear; Result.Kind:=mkUnknownCommand; Result.Text:='';
        Result.Add(TMathNode.Create(mkProse,Header));
      end;
    except Result.Free; raise; end;
    Exit;
  end;
  if Source[P] in ['^','_'] then
  begin
    Result:=TMathNode.Create(mkGroup); Result.Prefix:=Source[P]; Inc(P);
    try
      Q:=P; SkipTeXSpace(Source,Q); Result.Prefix:=Result.Prefix+Copy(Source,P,Q-P); P:=Q;
      if (P>Length(Source)) and not Tolerant then raise Exception.Create('A script needs an argument.');
      Result.Add(NestedAtom());
    except Result.Free; raise; end;
    Exit;
  end;
  if Source[P]='}' then
    if Tolerant then begin Inc(P); Exit(TMathNode.Create(mkText,'}')); end
    else raise Exception.Create('Unmatched closing brace.');
  if Source[P]='%' then Exit(CommentNode(Source,P,Length(Source)));
  if Source[P]='&' then begin Inc(P); Exit(TMathNode.Create(mkRaw,'&')); end;
  A:=P; Inc(P);
  while (P<=Length(Source)) and ((Ord(Source[P]) and $C0)=$80) do Inc(P);
  Result:=TMathNode.Create(mkText,Copy(Source,A,P-A));
end;
function TMathParser.Row(const Stop:string; TextCases:Boolean):TMathNode;
var N,Previous,List,Top:TMathNode; First:Integer; Token:string;
  procedure FinishCell;
  begin
    if (List.Children.Count=0) or ((List=Result) and (First=List.Children.Count)) then
      List.Add(TMathNode.Create(mkText));
  end;
begin
  Inc(Depth);
  if Depth>128 then begin Dec(Depth); raise Exception.Create('Formula nesting is too deep.'); end;
  try
    Result:=TMathNode.Create(mkRow); List:=Result; First:=0;
    try
      while P<=Length(Source) do begin
        if (Stop<>'') and (Copy(Source,P,Length(Stop))=Stop) and EndsToken(Source,Stop,P+Length(Stop)) then begin
          Closed:=True; Inc(P,Length(Stop)); FinishCell; Exit;
        end;
        N:=Atom();
        if N.GridSeparator then begin
          FinishCell; List:=Result; List.Add(N); First:=List.Children.Count;
          if TextCases and (N.Text='&') then List.Add(CaseText);
          Continue;
        end;
        if N.Kind=mkFraction then begin
          { TeX's incomplete fraction takes the preceding list as numerator.
            The denominator ends at the group or alignment cell boundary. }
          if List=Result then begin
            Top:=TMathNode(N.Children[0]).Add(TMathNode.Create(mkRow));
            Top.AdoptChildren(List,First);
            if Top.Children.Count=0 then Top.Add(TMathNode.Create(mkText));
            List.Add(N);
            List:=TMathNode(N.Children[1]).Add(TMathNode.Create(mkRow));
            Continue;
          end;
          Token:=N.TeX; N.Free;
          if not Tolerant then raise Exception.Create('Ambiguous fraction: '+Token);
          N:=SourceCommand(Token);
        end;
        Previous:=TMathNode(List.Children.Last);
        if (N.Kind=mkText) and (N.Text<>'') and (Previous<>nil) and (Previous.Kind=mkText) and
           (Previous.Text<>'') and ((N.Text[1] in ['0'..'9']) = (Previous.Text[1] in ['0'..'9'])) and
           (Pos(N.Text,'+-=<>*/:()[],;|')=0) and (Pos(Previous.Text,'+-=<>*/:()[],;|')=0) then
        begin Previous.Text:=Previous.Text+N.Text; N.Free; end
        else List.Add(N);
      end;
      Closed:=False;
      if (Stop<>'') and not Tolerant then raise Exception.Create('Unclosed group or environment: '+Stop);
      FinishCell;
    except Result.Free; raise; end;
  finally Dec(Depth); end;
end;
procedure AddInsertionSlots(N:TMathNode);
var I,K,Count,Last,AtIndex:Integer; Child,Slot:TMathNode; Group:Boolean;
    Gaps:array of Integer;
  procedure Mark(Index:Integer);
  begin
    if (Count>0) and (Gaps[Count-1]=Index) then Exit;
    if Count=Length(Gaps) then SetLength(Gaps,Count*2+8);
    Gaps[Count]:=Index; Inc(Count);
  end;
  function EditableText(Node:TMathNode):Boolean;
  begin
    Result:=(Node.Kind=mkText) and ((Node.Text='') or (Trim(Node.Text)<>'') or IsEmptyMathArgument(Node));
  end;
begin
  for I:=0 to N.Children.Count-1 do AddInsertionSlots(TMathNode(N.Children[I]));
  if (N.Kind<>mkRow) or (N.Children.Count=0) then Exit;
  Last:=N.Children.Count; Count:=0; Gaps:=nil;
  if not EditableText(TMathNode(N.Children.Last)) then Mark(Last);
  for I:=Last-1 downto 0 do
  begin
    Child:=TMathNode(N.Children[I]);
    Group:=(Child.Kind=mkGroup) and (Child.Prefix<>'') and
      ((Child.Prefix[1] in ['^','_','{']) or IsDelimiterGroup(Child) or InlineLiteralGroup(Child));
    if Group and (I+1<Last) and not EditableText(TMathNode(N.Children[I+1])) then Mark(I+1);
    if Group or (Child.Kind in [mkCommand,mkDefinition,mkUnknownCommand,mkEnvironment]) then
      if (I=0) or not EditableText(TMathNode(N.Children[I-1])) then Mark(I);
  end;
  if Count=0 then Exit;
  { Move each run once, even when every command needs a stop. }
  SetLength(N.Children.FItems,Last+Count);
  for I:=0 to Count-1 do begin
    AtIndex:=Gaps[I]; K:=AtIndex+Count-I;
    Slot:=TMathNode.Create(mkText); Slot.Parent:=N; Slot.Slot:=msCaret;
    if Last>AtIndex then
      Move(N.Children.FItems[AtIndex],N.Children.FItems[K],(Last-AtIndex)*SizeOf(Pointer));
    N.Children.FItems[K-1]:=Slot; Last:=AtIndex;
  end;
  Inc(N.Children.FCount,Count);
end;
procedure NumberNodes(N:TMathNode; var ID:Integer);
var I:Integer;
begin N.ID:=ID; Inc(ID); for I:=0 to N.Children.Count-1 do NumberNodes(TMathNode(N.Children[I]),ID); end;
function ParseMath(const Source:string; out Root:TMathNode; out Error:string; Macros:TMacroRegistry; Tolerant:Boolean;
  TextParser:TMathTextParser; AncestorScopes:TList; OuterDisplay:Boolean):Boolean;
var P:TMathParser; ID:Integer; Local:TMacroRegistry;
begin
  Root:=nil; Error:=''; Result:=False; P:=TMathParser.Create;
  try
    Local:=nil; P.Source:=Source; P.P:=1; P.Macros:=Macros; P.Tolerant:=Tolerant; P.TextParser:=TextParser;
    P.DisplayDepth:=Ord(OuterDisplay);
    if ContainsTeXDefinitions(Source,Macros) then begin
      if Macros<>nil then Local:=Macros.Clone else begin Local:=TMacroRegistry.Create; Local.Load('',GetCurrentDir); end;
      P.Macros:=Local; P.Scopes:=TList.Create;
      if AncestorScopes<>nil then P.Scopes.Assign(AncestorScopes);
      P.Scopes.Add(Local);
    end;
    try Root:=P.Row(''); PrepareCommutativeDiagrams(Root,P.Macros,TextParser); AddInsertionSlots(Root); ID:=0; NumberNodes(Root,ID); Result:=True;
    except on E:Exception do begin FreeAndNil(Root); Error:=E.Message; end; end;
  finally P.Scopes.Free; Local.Free; P.Free; end;
end;
procedure PrepareCommutativeDiagrams(Node:TMathNode; Macros:TMacroRegistry; TextParser:TMathTextParser);
var Model:TCommutativeDiagram; I,Start:Integer; Code,Error:string; Field:TCommutativeField; Formula,Body:TMathNode;
begin
  if Node.Kind=mkDiagram then Exit;
  if (Node.Kind=mkUnknownCommand) and IsCommutativeDiagram(Node.TeX) then begin
    Model:=TCommutativeDiagram.Create;
    try
      Code:=Node.TeX; if not Model.Load(Code) then Exit;
      Node.Kind:=mkDiagram; Node.Text:=Model.PackageName; Node.Prefix:=''; Node.Suffix:=''; Node.Children.Clear; Start:=0;
      for I:=0 to High(Model.Fields) do begin
        Field:=Model.Fields[I];
        if Field.First<Start then Continue;
        if Field.First>Start then Node.Add(TMathNode.Create(mkRaw,Copy(Code,Start+1,Field.First-Start)));
        Formula:=Node.Add(TMathNode.Create(mkFormula)); Formula.DiagramField:=I;
        if not ParseMath(Copy(Code,Field.First+1,Field.Last-Field.First),Body,Error,Macros,True,TextParser) then
          Body:=TMathNode.Create(mkText,Copy(Code,Field.First+1,Field.Last-Field.First));
        Formula.Add(Body); Start:=Field.Last;
      end;
      if Start<Length(Code) then Node.Add(TMathNode.Create(mkRaw,Copy(Code,Start+1,MaxInt)));
    finally Model.Free; end;
    Exit;
  end;
  for I:=0 to Node.Children.Count-1 do PrepareCommutativeDiagrams(TMathNode(Node.Children[I]),Macros,TextParser);
end;
procedure FoldMathSource(Root:TMathNode; const Ranges:TSourceRanges);
var Index:TMathSourceIndex;
  procedure Hide(Node:TMathNode);
  var Text:string;
  begin
    Text:=Node.TeX; Node.Children.Clear; FreeAndNil(Node.SourcePreview);
    Node.Kind:=mkRaw; Node.Text:=Text; Node.Prefix:=''; Node.Suffix:=''; Node.Hidden:=True;
  end;
  procedure Visit(Node:TMathNode);
  var R:TSourceRange; A,B,I,P,Q:Integer; Text:string; Kind:TMathKind; Child:TMathNode;
  begin
    A:=Node.SourceStart; B:=A+MathSourceLength(Node);
    for R in Ranges do if (R.Start<=A) and (R.Finish>=B) then begin Hide(Node); Exit; end;
    if (Node.Kind in [mkProse,mkText]) and (Node.Children.Count=0) then begin
      Inc(A,Length(Node.Prefix)); Text:=Node.Text; Kind:=Node.Kind; P:=0;
      for R in Ranges do if (R.Finish>A) and (R.Start<A+Length(Text)) then begin
        Q:=R.Start-A; if Q<0 then Q:=0; if Q<P then Q:=P;
        if Q>P then Node.Add(TMathNode.Create(Kind,Copy(Text,P+1,Q-P)));
        P:=R.Finish-A; if P>Length(Text) then P:=Length(Text);
        Child:=Node.Add(TMathNode.Create(mkRaw,Copy(Text,Q+1,P-Q))); Child.Hidden:=True;
      end;
      if Node.Children.Count>0 then begin
        if P<Length(Text) then Node.Add(TMathNode.Create(Kind,Copy(Text,P+1,MaxInt)));
        Node.Kind:=mkRow; Node.Text:='';
      end;
    end else for I:=0 to Node.Children.Count-1 do Visit(TMathNode(Node.Children[I]));
  end;
begin
  if Length(Ranges)=0 then Exit;
  Index:=TMathSourceIndex.Create(Root);
  try Visit(Root); finally Index.Free; end;
end;
procedure MathFields(Root:TMathNode; Fields:TList);
var I:Integer;
begin
  if Root.Hidden then Exit;
  if (Root.Kind=mkText) and (Root.Text<>'') and (Trim(Root.Text)='') and
     not IsEmptyMathArgument(Root) then Exit;
  if (Root.Kind in [mkText,mkProse,mkTextCommand]) or
     ((Root.Kind=mkCommand) and (Root.Children.Count=0)) then Fields.Add(Root);
  for I:=0 to Root.Children.Count-1 do MathFields(TMathNode(Root.Children[I]),Fields);
end;
function InstrumentText(Node:TMathNode):string;
var I:Integer;
begin
  if (Node.Kind in [mkDefinition,mkUnknownCommand,mkComment,mkVerbatim,mkDiagram,mkFormula]) or
      InlineLiteralGroup(Node) then Exit(Node.TeX);
  if (Node.Kind in [mkText,mkProse]) and (Node.Text<>'') then
    Exit('\PasTeXTextField{'+IntToStr(Node.ID)+'}{'+Node.Text+'}');
  Result:=Node.Prefix;
  if Node.Kind in MathTextKinds then Result:=Result+Node.Text;
  for I:=0 to Node.Children.Count-1 do Result:=Result+InstrumentText(TMathNode(Node.Children[I]));
  Result:=Result+Node.Suffix;
end;
function InstrumentMath(Root:TMathNode):string;
var I:Integer; Cmd:string; Transparent:Boolean;
begin
  if Root.NativePackage or InlineLiteralGroup(Root) then Exit(Root.TeX);
  if Root.Kind in [mkDefinition,mkUnknownCommand,mkComment,mkDiagram] then Exit(Root.TeX);
  if IsEmptyMathArgument(Root) then Exit(Root.TeX);
  Cmd:=Root.Text;
  { AMS row commands must reach the alignment directly. A measuring
    math box around intertext would put its noalign in math mode. }
  if Root.EquationMark or Root.Intertext or (Cmd='\shoveleft') or (Cmd='\shoveright') then Exit(Root.TeX);
  if (Root.Kind in [mkCommand,mkTextCommand]) and (SourceSpaceKind(Cmd)<>skNone) then Exit(Root.TeX);
  if Root.TextMode or ((Root.Kind=mkCommand) and (Cmd='\text')) then Exit(InstrumentText(Root));
  { Preserve native operator noads, italic correction and limit placement. }
  if (Root.Kind=mkCommand) and ((Cmd='\sum') or (Cmd='\prod') or
     (Cmd='\int') or (Cmd='\iint') or (Cmd='\iiint') or (Cmd='\oint') or
     (Cmd='\lim') or (Cmd='\bigcup') or (Cmd='\bigcap')) then
    Exit('\PasTeXOperator{'+IntToStr(Root.ID)+'}{'+Root.TeX+'}');
  Transparent:=(Root.FractionStart>=0) or (Cmd='\sqrt') or
    (Cmd='\bmod') or (Cmd='\mod') or (Cmd='\pmod') or (Cmd='\pod') or
    (Cmd='\underbrace') or (Cmd='\overbrace') or
    (Cmd='\overset') or (Cmd='\underset') or (Cmd='\stackrel');
  if (Root.Kind=mkTextCommand) or ((Root.Kind=mkText) and (Trim(Root.Text)<>'')) or
     ((Root.Kind=mkCommand) and not Transparent) then
  begin
    Result:='\PasTeXField{'+IntToStr(Root.ID)+'}{'+Root.TeX+'}';
    if (Cmd='\sin') or (Cmd='\cos') or (Cmd='\tan') or (Cmd='\log') or (Cmd='\ln') or (Cmd='\exp') then
      Result:='\mathop{'+Result+'}\nolimits';
    if (Cmd='+') or (Cmd='-') or (Cmd='\times') or (Cmd='\cdot') or (Cmd='\pm') then Result:='\mathbin{'+Result+'}';
    if (Cmd='=') or (Cmd='<') or (Cmd='>') or (Cmd='\leq') or (Cmd='\geq') or (Cmd='\neq') or (Cmd='\in') or (Cmd='\to') then Result:='\mathrel{'+Result+'}';
    Exit;
  end;
  if (Root.Kind=mkText) and (Trim(Root.Text)='') then
    Exit(Root.TeX);
  Result:=Root.Prefix;
  if Root.Kind in [mkText,mkRaw,mkCommand,mkTextCommand] then Result:=Result+Root.Text;
  for I:=0 to Root.Children.Count-1 do
    if TMathNode(Root.Children[I]).Hidden then Result:=Result+TMathNode(Root.Children[I]).TeX
    else if (Transparent or (Root.Prefix='^') or (Root.Prefix='_')) and
       not (TMathNode(Root.Children[I]).Kind in [mkGroup,mkOptional]) then
      Result:=Result+'{'+InstrumentMath(TMathNode(Root.Children[I]))+'}'
    else Result:=Result+InstrumentMath(TMathNode(Root.Children[I]));
  Result:=Result+Root.Suffix;
end;
function FindMath(const Source:string; StartAt:Integer; FirstOnly:Boolean):TMathSpans;
var I,J,A,B,N,GroupDepth,EnvDepth,Fallback:Integer; Command,CloseToken,Env:string;
    Closed,Display:Boolean;
  procedure AddSpan(After:Integer);
  begin
    if N=Length(Result) then SetLength(Result,4+2*N);
    Result[N].First:=I; Result[N].After:=After;
    Result[N].Start:=A; Result[N].Count:=B-A;
    Result[N].Environment:=Env; Result[N].DisplayMath:=Display;
    Inc(N); I:=After;
  end;
begin
  Result:=nil; N:=0; I:=StartAt; if I<1 then I:=1;
  while (I<=Length(Source)) and not (FirstOnly and (N>0)) do begin
    case Source[I] of
      '%':begin
        I:=TeXLineEnd(Source,I);
        Continue;
      end;
      '$':begin
        Env:=''; Display:=(I<Length(Source)) and (Source[I+1]='$');
        if Display then CloseToken:='$$' else CloseToken:='$';
        A:=I+Length(CloseToken);
      end;
      '\':begin
        J:=I;
        if not ReadVisibleCommand(Source,J,Command) or SkipURLTarget(Source,Command,J) then begin I:=J; Continue; end;
        Env:='';
        case Command of
          'ensuremath':begin
            { latex.ltx enters inline math only in text mode. }
            A:=J; SkipTeXSpace(Source,A);
            if (A>Length(Source)) or (Source[A] in ['}','&','$']) then begin I:=J; Continue; end;
            B:=A; Display:=False;
            if Source[A]='{' then begin
              ReadTeXGroup(Source,B,'{','}',False,@Closed);
              if not Closed then begin I:=J; Continue; end;
              Inc(A); Dec(B); AddSpan(B+1);
            end else begin
              ReadTeXArgument(Source,B); AddSpan(B);
            end;
            Continue;
          end;
          '(','[':begin
            A:=J; Display:=Command='[';
            if Display then CloseToken:='\]' else CloseToken:='\)';
          end;
          'begin':begin
            A:=J; Env:=ReadTeXGroup(Source,A,'{','}');
            if EquationKind(Env)=ekNone then begin I:=J; Continue; end;
            CloseToken:='\end{'+Env+'}'; Display:=Env<>'math';
          end;
          else begin I:=J; Continue; end;
        end;
      end;
      else begin Inc(I); Continue; end;
    end;
    B:=A; GroupDepth:=0; EnvDepth:=0; Fallback:=0;
    while B <= Length(Source) do
    begin
      if (Source[B]=CloseToken[1]) and (Copy(Source,B,Length(CloseToken))=CloseToken) then begin
        if (GroupDepth=0) and (EnvDepth=0) then Break;
        if Fallback=0 then Fallback:=B;
      end;
      if Source[B] = '%' then
        B:=TeXLineEnd(Source,B)
      else if Source[B] = '\' then begin
        J:=B; if SkipTeXLiteral(Source,J) then begin B:=J; Continue; end;
        if (B<Length(Source)) and (Source[B+1] in ['b','e']) then begin
          Command:=ReadTeXCommand(Source,J);
          if Command='begin' then Inc(EnvDepth)
          else if (Command='end') and (EnvDepth>0) then Dec(EnvDepth);
          B:=J; Continue;
        end;
        Inc(B);
      end else if Source[B]='{' then Inc(GroupDepth)
      else if (Source[B]='}') and (GroupDepth>0) then Dec(GroupDepth);
      Inc(B);
    end;
    { Keep incomplete groups editable while preferring the outer delimiter
      for valid nested text/math boxes. }
    if (B>Length(Source)) and (Fallback>0) then B:=Fallback;
    if B<=Length(Source) then AddSpan(B+Length(CloseToken)) else I:=A;
  end;
  SetLength(Result,N);
end;
end.
