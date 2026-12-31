unit ParagraphModel;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, MathModel, TeXMacros, TeXTables;
function ParseParagraph(const Source:string; Macros:TMacroRegistry):TMathNode;
{ Reuses matching top-level formulas and consumes the previous paragraph tree. }
function ReparseParagraph(const Source,OldSource:string; Macros:TMacroRegistry; Previous:TMathNode;
  InitialMode:TTeXConditionalMode=cmUnspecified):TMathNode;
function ParseParagraphSource(const Source:string; Macros:TMacroRegistry; First,Last:Integer):TMathNode;
function ParsePreambleCode(const Source:string; Macros:TMacroRegistry):TMathNode;
function InstrumentParagraph(Node:TMathNode):string;
function IsVerbatimField(Node:TMathNode):Boolean;
function ReadOnlyTable(Node:TMathNode):TTeXTable;
function IsDefinitionField(Node:TMathNode):Boolean;
function IsCodeField(Node:TMathNode):Boolean;
function HasCodeObjects(Node:TMathNode):Boolean;
function HasMacroDefinitions(Node:TMathNode):Boolean;
function IsMathField(Node:TMathNode):Boolean;
function IsProseGroup(Node:TMathNode):Boolean;
function IsSourcePreviewNode(Node:TMathNode):Boolean;
function IsLabelField(Node:TMathNode):Boolean;
function ProseFormatName(Node:TMathNode):string;
function ParagraphStyleName(Node:TMathNode; Registry:TMacroRegistry):string;
function DefinitionPreviewSource(const Text:string; Registry:TMacroRegistry=nil):string;
procedure PrepareDefinitionBodies(Root:TMathNode; Registry:TMacroRegistry);
implementation
uses TeXInputs, TeXBibliography, TeXTextStyle, TeXFontData, TeXUnicode, TeXPackagePreview, CommandDefinition, TikZModel, TeXDocument, MathSpacing, BeamerModel, TeXSectioning, SourceRanges, MathCommands;
type
  TParsedTable=class(TMathNode)
    Model:TTeXTable;
    destructor Destroy; override;
  end;
destructor TParsedTable.Destroy;
begin Model.Free; inherited Destroy; end;
function ReadOnlyTable(Node:TMathNode):TTeXTable;
begin
  { Only a table queried by the editor retains its cell index. Source
    edits replace the parse tree, so the index has the same lifetime. }
  if not (Node is TParsedTable) then Exit(nil);
  with TParsedTable(Node) do begin
    if Model=nil then begin
      Model:=TTeXTable.Create;
      if not Model.Load(TeX) then FreeAndNil(Model);
    end;
    Result:=Model;
  end;
end;
function ParseParagraphSource(const Source:string; Macros:TMacroRegistry; First,Last:Integer):TMathNode;
var Marker,Code:string; Point:Cardinal; Restored:Boolean;
  procedure Restore(Node:TMathNode);
  var I,P:Integer; Before,After:string; Kind:TMathKind;
  begin
    P:=Pos(Marker,Node.Text);
    if (P>0) and (Node.Kind in [mkText,mkProse]) then begin
      Kind:=Node.Kind; Before:=Copy(Node.Text,1,P-1); After:=Copy(Node.Text,P+Length(Marker),MaxInt);
      Node.Kind:=mkRow; Node.Text:=''; Node.Children.Clear;
      if Before<>'' then Node.Add(TMathNode.Create(Kind,Before));
      Node.Add(SourceCommand(Code,True));
      if After<>'' then Node.Add(TMathNode.Create(Kind,After));
      Restored:=True; Exit;
    end;
    for I:=0 to Node.Children.Count-1 do Restore(TMathNode(Node.Children[I]));
  end;
begin
  { Parse the surrounding structure once. Selected code stays opaque even
    while its braces or environment names are incomplete. }
  Point:=$E000;
  repeat Marker:=UTF8Encode(UnicodeString(WideChar(Point))); Inc(Point); until Pos(Marker,Source)=0;
  Code:=Copy(Source,First+1,Last-First); Restored:=False;
  Result:=ParseParagraph(ReplaceSourceRange(Source,First,Last,Marker),Macros);
  try
    Restore(Result);
    if not Restored or not Result.MatchesSource(Source) then raise Exception.Create('Invalid source selection');
  except Result.Free; raise; end;
end;
function ParsePreambleCode(const Source:string; Macros:TMacroRegistry):TMathNode;
var P,Q,First:Integer;
  procedure CodeUntil(Finish:Integer);
  begin
    if Finish<=First then Exit;
    if Trim(Copy(Source,First,Finish-First))='' then Result.Add(TMathNode.Create(mkProse,Copy(Source,First,Finish-First)))
    else Result.Add(SourceCommand(Copy(Source,First,Finish-First)));
  end;
begin
  Result:=TMathNode.Create(mkRow); P:=1; First:=1;
  while P<=Length(Source) do begin
    if Source[P]='%' then begin P:=TeXLineEnd(Source,P); Continue; end;
    if Source[P]='{' then begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Source[P]<>'\' then begin Inc(P); Continue; end;
    Q:=P;
    if ReadTeXDefinition(Source,Q) then begin
      CodeUntil(P); Result.Add(DefinitionNode(Copy(Source,P,Q-P))); P:=Q; First:=P;
    end else if not SkipTeXLiteral(Source,P) then ReadTeXCommand(Source,P);
  end;
  CodeUntil(P); PrepareDefinitionBodies(Result,Macros);
end;
function DefinitionPreviewSource(const Text:string; Registry:TMacroRegistry):string;
  function MathContent(const Source:string; Depth:Integer):Boolean;
  var P,A,Count,Slot:Integer; Command,Family,WordText:string; Info:TMacroInfo;
      HasMath,HasProse,HasAtom,Native:Boolean;
  begin
    HasMath:=False; HasProse:=False; HasAtom:=False; P:=1;
    while P<=Length(Source) do begin
      SkipTeXSpace(Source,P); if P>Length(Source) then Break;
      if Source[P]='\' then begin
        if SkipTeXLiteral(Source,P) then begin HasProse:=True; Continue; end;
        Command:=ReadTeXCommand(Source,P);
        if (Command='begin') or (Command='end') then begin
          Family:=ReadTeXGroup(Source,P,'{','}');
          Native:=MathGridKind(Family)<>mgNone;
          HasMath:=HasMath or Native; HasProse:=HasProse or not Native; Continue;
        end;
        Native:=not IsTextStyleSwitch(Command) and not IsCitationCommand(Command) and not IsLabelReference(Command) and
          ((Command='text') or (Copy(Command,1,4)<>'text')) and (Command<>'emph') and
          (Command<>'underline') and (Command<>'label') and (Command<>'space') and (Length(Command)>1) and
          ((MathArgumentCount(Command)>=0) or TeXSymbol('\'+Command,Family,Slot) or
           (Command='left') or (Command='right') or (Command='middle') or (Copy(Command,1,3)='big'));
        Info:=nil; if Registry<>nil then Info:=Registry.Find(Command);
        if not Native and (Info<>nil) and Info.Expandable and (Depth<8) then Native:=MathContent(Info.Body,Depth+1);
        HasMath:=HasMath or Native;
        if not Native and (Info<>nil) and Info.Expandable and not IsTextStyleSwitch(Command) then HasProse:=True;
        if not Native and ((Copy(Command,1,4)='text') or (Command='emph') or (Command='underline') or
           IsKernelLogo(Command) or IsCitationCommand(Command) or IsLabelReference(Command)) then HasProse:=True;
        if Native or HasProse then begin
          SkipTeXSpace(Source,P); if Copy(Source,P,1)='[' then ReadTeXGroup(Source,P,'[',']');
          SkipTeXSpace(Source,P); while Copy(Source,P,1)='{' do begin ReadTeXGroup(Source,P,'{','}'); SkipTeXSpace(Source,P); end;
        end;
        Continue;
      end;
      if (Source[P]='#') and (P<Length(Source)) and (Source[P+1] in ['1'..'9']) then begin Inc(P,2); Continue; end;
      if Source[P] in ['a'..'z','A'..'Z'] then begin
        A:=P; Count:=0;
        while (P<=Length(Source)) and (Source[P] in ['a'..'z','A'..'Z']) do begin
          if Source[P] in ['a'..'z'] then Inc(Count); Inc(P);
        end;
        WordText:=Copy(Source,A,P-A); HasAtom:=True;
        if (Length(WordText)>2) and (Count>1) then HasProse:=True;
        Continue;
      end;
      if Source[P] in ['^','_','+','-','=','<','>','/','*','(',')','[',']'] then HasMath:=True
      else if Source[P] in ['0'..'9'] then HasAtom:=True
      else if (Ord(Source[P])>=128) or (Source[P]='$') then HasProse:=True;
      Inc(P);
    end;
    Result:=(HasMath or HasAtom) and not HasProse;
  end;
begin
  Result:=Text;
  if (Length(FindMath(Text))=0) and MathContent(Text,0) then Result:='$'+Text+'$';
end;
procedure PrepareDefinitionBodies(Root:TMathNode; Registry:TMacroRegistry);
var I:Integer; Field,Body,Formula:TMathNode; Text,Error:string; Definition:TCommandDefinition;
begin
  if Root.HasDefinitionFields then begin
    Field:=TMathNode(Root.Children[1]);
    if Field.Kind=mkProse then begin
      Text:=Field.Text; Body:=nil;
      if ReadCommandDefinition(Root.TeX,Definition) and (Definition.Command='DeclareMathOperator') then
        Body:=ParseParagraph(Text,Registry)
      else if DefinitionPreviewSource(Text,Registry)<>Text then begin
        Formula:=TMathNode.Create(mkFormula);
        if ParseMath(Text,Body,Error,Registry,True,@ParseParagraph) then Formula.Add(Body)
        else Formula.Add(TMathNode.Create(mkText,Text));
        Body:=Formula;
      end else Body:=ParseParagraph(Text,Registry);
      Field.Kind:=mkRow; Field.Text:=''; Field.Add(Body);
    end;
  end;
  for I:=0 to Root.Children.Count-1 do PrepareDefinitionBodies(TMathNode(Root.Children[I]),Registry);
end;
function ParagraphStyleName(Node:TMathNode; Registry:TMacroRegistry):string;
var P:Integer; Command:string;
begin
  Result:='@heading:';
  while Node<>nil do begin
    P:=1; Command:=ReadTeXCommand(Node.Prefix,P);
    if SectionIndex(Command)>=0 then begin
      Result:='@heading:\'+Command; if Copy(Node.Prefix,P,1)='*' then Result:=Result+'*'; Exit;
    end;
    if (Node.Kind=mkEnvironment) and ((Node.Text='proof') or ((Registry<>nil) and Registry.IsTheorem(Node.Text))) then Exit('@theorem:'+Node.Text);
    Node:=Node.Parent;
  end;
end;
function IsCodeField(Node:TMathNode):Boolean;
var Child:TMathNode;
begin
  Result:=False; Child:=nil;
  while Node<>nil do begin
    if Node.Kind in [mkUnknownCommand,mkComment] then Exit(True);
    if Node.Kind=mkDefinition then begin
      if (Node.Children.Count<>2) or (Child=TMathNode(Node.Children[0])) or
        (TMathNode(Node.Children[1]).Kind=mkProse) then Exit(True);
    end;
    Child:=Node;
    Node:=Node.Parent;
  end;
end;
function HasCodeObjects(Node:TMathNode):Boolean;
var I:Integer;
begin
  if Node.Kind in [mkDefinition,mkUnknownCommand,mkComment] then Exit(True);
  for I:=0 to Node.Children.Count-1 do if HasCodeObjects(TMathNode(Node.Children[I])) then Exit(True);
  Result:=False;
end;
function IsDefinitionField(Node:TMathNode):Boolean;
begin
  while Node<>nil do begin
    if Node.Kind=mkDefinition then Exit(True);
    Node:=Node.Parent;
  end;
  Result:=False;
end;
function HasMacroDefinitions(Node:TMathNode):Boolean;
var I:Integer;
begin
  if (Node.Kind=mkDefinition) or Node.SectionChange or Node.LayoutChange then Exit(True);
  for I:=0 to Node.Children.Count-1 do if HasMacroDefinitions(TMathNode(Node.Children[I])) then Exit(True);
  Result:=False;
end;
function IsLabelField(Node:TMathNode):Boolean;
begin
  while Node<>nil do begin
    if (Node.Kind=mkCommand) and (Node.Text='\label') then Exit(True);
    Node:=Node.Parent;
  end;
  Result:=False;
end;
function ProseFormatName(Node:TMathNode):string;
var P:Integer; Command:string;
begin
  Result:='';
  if (Node=nil) or (Node.Kind<>mkGroup) or IsMathField(Node) then Exit;
  if Copy(Node.Prefix,1,2)='{\' then begin
    P:=2; Command:=ReadTeXCommand(Node.Prefix,P);
    if IsTextStyleSwitch(Command) then Result:='\'+Command;
    Exit;
  end;
  P:=1; Command:=ReadTeXCommand(Node.Prefix,P);
  if IsTextFormat(Command) or (Command='textcolor') then Result:='\'+Command;
end;
function IsVerbatimField(Node:TMathNode):Boolean;
begin
  while Node<>nil do begin
    if (Node.Kind=mkVerbatim) or InlineLiteralGroup(Node) then Exit(True);
    Node:=Node.Parent;
  end;
  Result:=False;
end;

function IsMathField(Node:TMathNode):Boolean;
begin
  Result:=False;
  while Node<>nil do
  begin
    if Node.TextMode then Exit(False);
    if Node.Kind=mkFormula then Exit(True);
    Node:=Node.Parent;
  end;
end;

function IsProseGroup(Node:TMathNode):Boolean;
begin
  Result:=(Node<>nil) and (Node.Kind=mkGroup) and (Node.Prefix='{') and
    ((Node.Parent=nil) or (Node.Parent.Kind=mkRow)) and not IsMathField(Node);
end;
function IsSourcePreviewNode(Node:TMathNode):Boolean;
var Parent:TMathNode;
begin
  Result:=False; if Node=nil then Exit;
  if Node.Kind in [mkFormula,mkSource] then Exit(True);
  if Node.Hidden or Node.SourceEditing or (Node.Kind=mkDiagram) then Exit;
  Parent:=Node.Parent;
  while Parent<>nil do begin
    if (Parent.Kind in [mkFormula,mkDiagram,mkSource]) or Parent.SourceEditing then Exit;
    Parent:=Parent.Parent;
  end;
  Result:=IsProseGroup(Node) or (Copy(Node.Prefix,1,1)='\') or
    (Node.Kind in [mkCommand,mkTextCommand,mkDefinition,mkUnknownCommand,mkVerbatim]);
end;

function ParseParagraph(const Source:string; Macros:TMacroRegistry):TMathNode;
begin Result:=ReparseParagraph(Source,'',Macros,nil); end;

function ReparseParagraph(const Source,OldSource:string; Macros:TMacroRegistry; Previous:TMathNode;
  InitialMode:TTeXConditionalMode):TMathNode;
var Spans:TMathSpans; Serial,Nesting,NextSpan,FrameDepth,NextChild,ChangeStart,ChangeEnd,OldEnd:Integer; Scope:TMacroRegistry; Scopes:TList; HasDefinitions,OwnScope:Boolean;
    ShortVerbs,WordStops:TSysCharSet; Visible:string; Unclosed:TUnclosedTests;
  function ReuseFormula(Parent:TMathNode; First,After:Integer):Boolean;
  var Child:TMathNode;
  begin
    Result:=False;
    while NextChild<Previous.Children.Count do begin
      Child:=TMathNode(Previous.Children[NextChild]); Inc(NextChild);
      if Child.Kind<>mkFormula then Continue;
      { An editor may have already written new text into the changed node.
        Parse that span again so new tokens and argument boundaries take effect. }
      if ((After-1<=ChangeStart) or (First-1>=ChangeEnd)) and
         Child.MatchesSource(Source,First-1,After-1) then begin
        Parent.Add(TMathNode(Previous.Children.Take(NextChild-1)));
        Result:=True;
      end;
      Exit;
    end;
  end;
  function KnownTextCommand(const Name:string):Boolean;
  begin
    Result:=IsKernelLogo(Name) or (Name='space') or (Name=' ') or
      (Name='textbackslash') or (Name='textbraceleft') or (Name='textbraceright') or
      (Name='textless') or (Name='textgreater') or
      (Name='textunderscore') or (Name='textasciicircum') or (Name='textasciitilde') or (Name='textbar') or
      IsLabelReference(Name) or
      (Name='includegraphics') or (Name='includepdf') or (Name='bibliography') or (Name='bibliographystyle') or
      (Name='setcounter') or (Name='leavevmode') or (Name='nointerlineskip') or
      (Name='caption') or (Name='captionof') or (Name='footnote') or (Name='footnotetext') or
      (Name='footnotemark') or (Name='marginpar') or
      (Name='\') or (Name='newline') or (Name='par') or (Name='linebreak') or (Name='nolinebreak') or
      (Name='pagebreak') or (Name='nopagebreak') or (Name='newpage') or (Name='clearpage') or
      (Name='onecolumn') or (Name='twocolumn') or
      (Name='$') or (Name='%') or (Name='&') or (Name='#') or (Name='_') or (Name='{') or (Name='}') or
      IsCitationCommand(Name);
  end;

  function ItemEnvironment(const Name:string):string;
  const Lists:array[0..2] of string=('itemize','enumerate','description');
  var Info:TEnvironmentMacro; List:string;
  begin
    for List in Lists do if Name=List then Exit(List);
    Info:=Scope.FindEnvironment(Name);
    if Info<>nil then
      for List in Lists do if Pos('\begin{'+List+'}',Info.Body)>0 then Exit(List);
    Result:='';
  end;

  function RenderedEnvironment(const Name:string):Boolean;
  begin
    Result:=FloatEnvironment(Name) or Scope.IsTheorem(Name) or
      (Name='subequations') or (Name='adjustbox') or (Name='landscape') or (Name='abstract') or (Name='proof') or (Name='center') or (Name='flushleft') or (Name='flushright') or
      (Name='itemize') or (Name='enumerate') or (Name='description') or (Name='thebibliography') or
      (Name='multicols') or (Name='multicols*') or
      (Name='quote') or (Name='quotation') or (Name='verse') or (Name='minipage') or (Name='tcolorbox') or
      (Scope.Presentation and BeamerEnvironment(Name));
  end;

  procedure Number(Node:TMathNode);
  var I:Integer;
  begin
    Node.ID:=Serial; Inc(Serial);
    for I:=0 to Node.Children.Count-1 do Number(TMathNode(Node.Children[I]));
  end;

  function Part(var P:Integer; Limit:Integer; Grouped:Boolean; Mode:TTeXConditionalMode=cmText;
    const StopEnv:string=''; const StopItem:string=''; StopColumn:Boolean=False):TMathNode;
  var A,Q,I,J,K,MathStart,MathEnd,EndAt,CellEnd:Integer; Cmd,Env,Error,Token:string;
      Node,MathRoot,Option,RowNode,CellNode:TMathNode; Editable,Structural,Starred,LayoutChange:Boolean;
      Table:TTeXTable; TableRow:TTableRow; SavedScope,LocalScope:TMacroRegistry; Info:TMacroInfo; Count:Integer;
      Entry:TDiagramOption; TitleNode:TMathNode; FirstAt,LastAt,After:Integer;
      Space:THorizontalSpace; Alignment:TParagraphAlignment; Penalty:Integer;
      PenaltyKind:TTeXPenaltyKind;
      PenaltyMode:TTeXPenaltyMode;
      KeepNext:Boolean;
      SkipAssignment:TParagraphSkipAssignment; Definition:TEnvironmentMacro;
      LengthAssignment:TLayoutLengthAssignment;
      Frame:TBeamerFrame; Zoom:TBeamerZoom; Role,Overlay:string;
      Vertical:TTeXConditionalMode; Processed:Integer;
    { A group inherits the list that contains it. A paragraph in a vertical
      box enters normal horizontal mode until the next paragraph break. }
    procedure Advance(Child:TMathNode);
    var Name:string; At:Integer;
    begin
      if (Mode=cmRestrictedText) or Child.Hidden or Child.LayoutChange then Exit;
      case Child.Kind of
        mkComment,mkDefinition:Exit;
        mkRow:begin Mode:=Child.ListMode; Exit; end;
        mkProse:if (Mode=cmText) or (Trim(Child.Text)='') then Exit;
        mkGroup:if (Child.Prefix='{') or (Child.Prefix='\begingroup') or (Child.Prefix='\bgroup') then begin
          Mode:=TMathNode(Child.Children[0]).ListMode; Exit;
        end;
        mkEnvironment:if Child.Text<>'minipage' then begin Mode:=Vertical; Exit; end;
        mkUnknownCommand,mkCommand,mkTextCommand:begin
          Name:=Child.Text;
          if (Child.Kind=mkUnknownCommand) and (Child.Children.Count>0) then Name:=TMathNode(Child.Children[0]).Text;
          At:=1; Name:=ReadTeXCommand(Name,At);
          case Name of
            'par','newpage','clearpage','onecolumn','twocolumn','hrule':begin Mode:=Vertical; Exit; end;
            'color','label','typeout','hbox','vbox','vtop','vskip','vspace','nointerlineskip':Exit;
          end;
          if IsTextStyleSwitch(Name) then Exit;
        end;
      end;
      Mode:=cmText;
    end;
    function ArgumentMode:TTeXConditionalMode;
    begin
      case Cmd of
        'parbox','vbox','vtop','footnote','marginpar':Exit(cmInternalVertical);
      end;
      if (Mode=cmRestrictedText) or ((Info<>nil) and PackageTextBox(Info.PreviewAdapter)) then
        Exit(cmRestrictedText);
      Result:=cmText;
    end;
    function EnvironmentMode:TTeXConditionalMode;
    begin
      case Env of
        'minipage','tcolorbox','figure','figure*','table','table*','wrapfigure','wraptable':Result:=cmInternalVertical;
        'adjustbox':Result:=cmRestrictedText;
        else Result:=Vertical;
      end;
    end;
    { Groups inside a cell or frame end at the edge of that source range. }
    function ReadGroup(var At:Integer; Left,Right:Char; Literal:Boolean=False; Closed:PBoolean=nil):string; inline;
    begin Result:=ReadTeXGroup(Source,At,Left,Right,Literal,Closed,Limit); end;
    procedure ReadTextGroup(Field:TMathNode; Literal:Boolean);
    var Start:Integer; Closed:Boolean; Text:string;
    begin
      Start:=P; Text:=ReadGroup(P,'{','}',Literal,@Closed);
      Field.Prefix:=Copy(Source,Start,P-Start-Length(Text)-Ord(Closed));
      Field.Add(TMathNode.Create(mkProse,Text));
      if Closed then Field.Suffix:='}';
    end;
    procedure OptionalText(Field:TMathNode; Start:Integer; ArgMode:TTeXConditionalMode=cmText);
    var OpenAt,First,Last:Integer; Closed:Boolean;
    begin
      OpenAt:=Q; First:=OpenAt+1; Field.Prefix:=Copy(Source,Start,First-Start);
      P:=OpenAt; ReadGroup(P,'[',']',False,@Closed);
      Last:=P-1-Ord(Closed);
      Field.Add(Part(First,Last,False,ArgMode));
      if Closed then Field.Suffix:=']';
    end;
    procedure ReadArguments(Count:Integer);
    var I,Q,Opening:Integer; Param:TDocumentParameter; Span:TArgumentRange;
        Seen:TTeXArgumentSet; Literal:Boolean; Option:TMathNode;
    begin
      Seen:=[];
      for I:=1 to Count do begin
        ReadPreviewSeparator(Node,Info,I,Source,P,Limit);
        Q:=P; SkipTeXSpace(Source,Q);
        if Info<>nil then Param:=Info.InvocationParameter(I,Source,P,Limit,Seen) else Param.Kind:='m';
        if Param.Kind in SpecialParameters then begin
          Literal:=PackageLiteralArgument(Info.PreviewAdapter,Info.PreviewName,I);
          Option:=ParameterNode(Source,P,Limit,Param,Span,Literal);
          if Option=nil then Break;
          Node.Add(Option);
          if Option.Kind=mkRaw then Continue;
          Opening:=Span.First;
          if Span.Finish=0 then Option.Add(TMathNode.Create(mkProse))
          else if Literal then Option.Add(TMathNode.Create(mkProse,Copy(Source,Opening,Span.After-Opening)))
          else Option.Add(Part(Opening,Span.After-1,False));
          if Info.PreviewName<>'' then Option.Hidden:=not PackageVisibleArgument(Info.PreviewAdapter,Info.PreviewName,I);
          Continue;
        end;
        if (Q>Limit) or ((Node.Kind=mkEnvironment) and (Copy(Source,Q,5)='\end{')) then Break;
        if Source[Q]='{' then begin
          Option:=Node.Add(TMathNode.Create(mkGroup));
          if (Info<>nil) and PackageLiteralArgument(Info.PreviewAdapter,Info.PreviewName,I) then ReadTextGroup(Option,True)
          else begin
            Option.Prefix:=Copy(Source,P,Q+1-P); P:=Q+1; Option.Add(Part(P,Limit,True,ArgumentMode));
            if (P<=Limit) and (Source[P]='}') then begin Option.Suffix:='}'; Inc(P); end;
          end;
        end else begin
          Opening:=Q;
          if Source[Q]='\' then begin ReadTeXCommand(Source,Q); Option:=TMathNode.Create(mkTextCommand,Copy(Source,Opening,Q-Opening)); end
          else begin NextUTF8CodePoint(Source,Q); Option:=TMathNode.Create(mkProse,Copy(Source,Opening,Q-Opening)); end;
          Node.Add(Option); Option.Prefix:=Copy(Source,P,Opening-P); P:=Q;
        end;
        if (Info<>nil) and (Info.PreviewName<>'') then Option.Hidden:=not PackageVisibleArgument(Info.PreviewAdapter,Info.PreviewName,I);
      end;
    end;
    procedure ReadBody;
    begin
      Node.Add(Part(P,Limit,False,EnvironmentMode,Env));
      if Copy(Source,P,Length(Env)+6)='\end{'+Env+'}' then begin
        Node.Suffix:='\end{'+Env+'}'; Inc(P,Length(Node.Suffix));
      end;
    end;
    procedure ControlWordSpace(Field:TMathNode; Primitive:Boolean=False);
    var Q,Lines:Integer;
    begin
      if (Cmd='') or not (Cmd[1] in ['a'..'z','A'..'Z']) or
        ((Field.Kind<>mkUnknownCommand) and ((Field.Children.Count<>0) or (not Primitive and (Field.Text<>'\'+Cmd)))) or
        ((Field.Kind=mkUnknownCommand) and (Field.TeX<>'\'+Cmd)) or
        (Field.Prefix<>'') or (Field.Suffix<>'') then Exit;
      Q:=P; Lines:=0;
      while (Q<=Limit) and (Source[Q] in [' ',#9,#10,#13]) do begin
        if SourceLineEndsAt(Source,Q) then Inc(Lines); Inc(Q);
      end;
      if Lines<2 then begin Field.Suffix:=Copy(Source,P,Q-P); P:=Q; end;
    end;
    procedure BeamerArgument(Parent:TMathNode; const Role:string='');
    var First,Last,After:Integer; Field:TMathNode;
    begin
      First:=P; SkipTeXSpace(Source,First);
      if (First>Limit) or (Source[First]<>'{') then Exit;
      After:=First; ReadGroup(After,'{','}');
      Last:=After; if Copy(Source,Last-1,1)='}' then Dec(Last);
      Field:=Parent.Add(TMathNode.Create(mkGroup,Role));
      if Role='' then Field.Text:='@beamer:argument';
      Field.Prefix:=Copy(Source,P,First-P+1);
      P:=First+1; Field.Add(Part(P,Last-1,False)); Field.Suffix:=Copy(Source,Last,After-Last); P:=After;
    end;
    procedure FrameField(First,After,Next:Integer; const Role:string);
    var Field:TMathNode;
    begin
      if First=0 then Exit;
      Field:=Node.Add(TMathNode.Create(mkGroup,Role)); P:=First;
      Field.Add(Part(P,After-1,False)); Field.Suffix:=Copy(Source,After,Next-After);
    end;
  begin
    Inc(Nesting);
    if Nesting>128 then begin Dec(Nesting); raise Exception.Create('Paragraph nesting is too deep.'); end;
    SavedScope:=Scope; LocalScope:=nil;
    if HasDefinitions and (Grouped or (StopEnv<>'')) then begin
      LocalScope:=Scope.Clone; Scope:=LocalScope; Scopes.Add(Scope);
    end;
    try
    Result:=TMathNode.Create(mkRow);
    if Mode=cmInternalVertical then Vertical:=cmInternalVertical else Vertical:=cmVertical;
    Processed:=0;
    try
      while True do
      begin
        while Processed<Result.Children.Count do begin
          Advance(TMathNode(Result.Children[Processed])); Inc(Processed);
        end;
        if P>Limit then Break;
        if Grouped and (Source[P]='}') then Break;
        if (StopEnv='@group') and (Copy(Source,P,9)='\endgroup') and
          ((P+9>Limit) or not (Source[P+9] in ['a'..'z','A'..'Z'])) then Break;
        if (StopEnv='@bgroup') and (Copy(Source,P,7)='\egroup') and
          ((P+7>Limit) or not (Source[P+7] in ['a'..'z','A'..'Z'])) then Break;
        if StopColumn and (Copy(Source,P,7)='\column') and ((P+7>Limit) or not (Source[P+7] in ['a'..'z','A'..'Z'])) then Break;
        if (StopEnv<>'') and (Copy(Source,P,Length(StopEnv)+6)='\end{'+StopEnv+'}') then Break;
        { Parts visit source in order. Skip spans consumed by literal commands
          instead of searching every equation for every word in a paragraph. }
        while (NextSpan<Length(Spans)) and (Spans[NextSpan].First<P) do Inc(NextSpan);
        if (NextSpan<Length(Spans)) and (Spans[NextSpan].First=P) and (Spans[NextSpan].After<=Limit+1) then begin
          I:=NextSpan; Inc(NextSpan);
          if (Previous<>nil) and (Nesting=1) and ReuseFormula(Result,P,Spans[I].After) then begin
            P:=Spans[I].After; Continue;
          end;
          MathStart:=Spans[I].Start; MathEnd:=MathStart+Spans[I].Count;
          if HasAlignmentCount(Spans[I].Environment) then
            ReadTeXGroup(Source,MathStart,'{','}',False,nil,MathEnd-1);
          Node:=Result.Add(TMathNode.Create(mkFormula));
          Node.Prefix:=Copy(Source,P,MathStart-P);
          Node.Suffix:=Copy(Source,MathEnd,Spans[I].After-MathEnd);
          if not ParseMath(Copy(Source,MathStart,MathEnd-MathStart),MathRoot,Error,Scope,True,
            @ParagraphModel.ParseParagraph,Scopes,OuterMathMode(Spans[I].DisplayMath,Spans[I].Environment)) then
            MathRoot:=TMathNode.Create(mkText,Copy(Source,MathStart,MathEnd-MathStart));
          Node.Add(MathRoot);
          P:=Spans[I].After; Continue;
        end;
        A:=P;
        if Source[P] in ShortVerbs then begin
          Q:=ShortVerbEnd(Source,P,Limit);
          if Q>0 then begin
            Node:=Result.Add(TMathNode.Create(mkGroup,'\verb'));
            Node.Prefix:=Source[P]; Node.Suffix:=Node.Prefix;
            Node.Add(TMathNode.Create(mkProse,Copy(Source,P+1,Q-P-2)));
            P:=Q; Continue;
          end;
          Inc(P); Result.Add(TMathNode.Create(mkProse,Copy(Source,A,1))); Continue;
        end;
        if Source[P]='%' then begin Result.Add(CommentNode(Source,P,Limit)); Continue; end;
        if Source[P]='\' then
        begin
          Q:=P;
          if ReadEngineConditional(Source,Scope.Engine,Q,FirstAt,LastAt,Scope,Mode,@Unclosed) and (Q<=Limit+1) then begin
            P:=FirstAt; Node:=Part(P,LastAt-1,False,Mode);
            Node.Prefix:=Copy(Source,A,FirstAt-A); Node.Suffix:=Copy(Source,LastAt,Q-LastAt);
            Result.Add(Node); P:=Q; Continue;
          end;
          if ReadTeXDeclaration(Source,Q,Scope,@LayoutChange) then begin
            P:=Min(Q,Limit+1);
            if LayoutChange then begin
              if Source[P-1]<>'}' then while (P<=Limit) and (Source[P] in [' ',#9]) do Inc(P);
              Node:=TMathNode.Create(mkCommand,Copy(Source,A,P-A)); Node.LayoutChange:=True;
            end else Node:=DefinitionNode(Copy(Source,A,P-A));
            Result.Add(Node);
            Scope.ApplyDefinition(Node.TeX,Scopes);
            Continue;
          end;
          Node:=RegisterOutputNode(Source,P,Limit+1,Scope,mkTextCommand);
          if Node<>nil then begin Result.Add(Node); Continue; end;
          Cmd:=ReadBodyCommand(Source,P);
          if (StopItem<>'') and (Cmd=StopItem) then begin P:=A; Break; end;
          Node:=InlineLiteralNode(Source,Cmd,A,P,Limit);
          if Node<>nil then begin Result.Add(Node); Continue; end;
          if Cmd='color' then begin
            ReadGroup(P,'[',']'); ReadGroup(P,'{','}');
            Result.Add(TMathNode.Create(mkTextCommand,Copy(Source,A,P-A))); Continue;
          end;
          if (Cmd='begingroup') or (Cmd='bgroup') then begin
            Node:=Result.Add(TMathNode.Create(mkGroup)); Node.Prefix:=Copy(Source,A,P-A);
            if Cmd='begingroup' then begin Env:='@group'; Error:='endgroup'; end
            else begin Env:='@bgroup'; Error:='egroup'; end;
            Node.Add(Part(P,Limit,Cmd='bgroup',Mode,Env));
            Q:=P;
            if (Cmd='bgroup') and (Copy(Source,P,1)='}') then Inc(Q)
            else if ReadTeXCommand(Source,Q)<>Error then Q:=P;
            Node.Suffix:=Copy(Source,P,Q-P); P:=Q;
            Continue;
          end;
          if Scope.Presentation and ((Cmd='begin') or (Cmd='frame')) and ReadBeamerFrame(Source,A,Frame) then begin
            Frame.BodyAfter:=Min(Frame.BodyAfter,Limit+1); Frame.After:=Min(Frame.After,Limit+1);
            Node:=Result.Add(TMathNode.Create(mkEnvironment,'frame'));
            FirstAt:=Frame.BodyFirst;
            if Frame.SubtitleFirst>0 then FirstAt:=Frame.SubtitleFirst;
            if Frame.TitleFirst>0 then FirstAt:=Frame.TitleFirst;
            Node.Prefix:=Copy(Source,A,FirstAt-A);
            LastAt:=Frame.BodyFirst; if Frame.SubtitleFirst>0 then LastAt:=Frame.SubtitleFirst;
            FrameField(Frame.TitleFirst,Frame.TitleAfter,LastAt,'@beamer:frametitle');
            FrameField(Frame.SubtitleFirst,Frame.SubtitleAfter,Frame.BodyFirst,'@beamer:framesubtitle');
            P:=Frame.BodyFirst; Inc(FrameDepth);
            try Node.Add(Part(P,Frame.BodyAfter-1,False)); finally Dec(FrameDepth); end;
            Node.Suffix:=Copy(Source,Frame.BodyAfter,Frame.After-Frame.BodyAfter); P:=Frame.After; Continue;
          end;
          if Scope.Presentation and (Cmd='column') then begin
            ReadGroup(P,'[',']'); ReadGroup(P,'{','}');
            Node:=Result.Add(TMathNode.Create(mkEnvironment,'column')); Node.Prefix:=Copy(Source,A,P-A);
            Node.Add(Part(P,Limit,False,cmInternalVertical,StopEnv,'',True)); Continue;
          end;
          if Scope.Presentation and (Cmd='maketitle') and (FrameDepth=0) then begin
            Node:=Result.Add(TMathNode.Create(mkEnvironment,'frame'));
            RowNode:=Node.Add(TMathNode.Create(mkRow));
            Node:=RowNode.Add(TMathNode.Create(mkGroup,'@beamer:titlepage'));
            Node.Prefix:=Copy(Source,A,P-A); Continue;
          end;
          if Scope.Presentation and BeamerCommand(Cmd) then begin
            if (Cmd='framezoom') and ReadBeamerZoom(Source,A,Zoom) then begin
              Node:=Result.Add(TMathNode.Create(mkGroup,'@beamer:framezoom'));
              P:=Zoom.After; Node.Prefix:=Copy(Source,A,P-A); Continue;
            end;
            Role:=Cmd; if (Cmd='onslide') and (Copy(Source,P,1)='*') then begin Inc(P); Role:='only'; end
            else if (Cmd='onslide') and (Copy(Source,P,1)='+') then begin Inc(P); Role:='visible'; end
            else if (Cmd='usebeamerfont') and (Copy(Source,P,1)='*') then Inc(P);
            Overlay:=ReadBeamerOverlay(Source,P);
            if (Cmd='pause') or (Cmd='frametitle') or (Cmd='framesubtitle') or (Cmd='usebeamercolor') then begin
              Q:=P; SkipTeXSpace(Source,Q); if Copy(Source,Q,1)='[' then begin ReadGroup(Q,'[',']'); P:=Q; end;
            end;
            Node:=Result.Add(TMathNode.Create(mkGroup,'@beamer:'+Role)); Node.Prefix:=Copy(Source,A,P-A);
            Count:=1; if Cmd='alt' then Count:=2 else if Cmd='temporal' then Count:=3
            else if (Cmd='pause') or (Cmd='titlepage') or (Cmd='maketitle') then Count:=0;
            for I:=1 to Count do BeamerArgument(Node);
            if (Overlay='') and (Copy(Source,P,1)='<') then begin
              Q:=P; ReadBeamerOverlay(Source,P); Node.Suffix:=Copy(Source,Q,P-Q);
            end;
            Continue;
          end;
          if ReadParagraphAlignment(Cmd,Alignment) then begin
            Info:=Scope.Find(Cmd);
            if UsesStandardDefinition(Info) then begin
              Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
              ControlWordSpace(Node); Continue;
            end;
          end;
          Q:=P;
          if (ReadParagraphSkipAssignment(Source,Cmd,Q,SkipAssignment,Scope.Engine,RegistryLengths(Scope)) or
              ReadLayoutLengthAssignment(Source,Cmd,Q,LengthAssignment,[llTopSkip]+ParagraphLengthRegisters,Scope.Engine,RegistryLengths(Scope)) or
              ReadParagraphShape(Source,Cmd,Q,RegistryLengths(Scope))) and (Q<=Limit+1) and
             UsesStandardDefinition(Scope.Find(Cmd)) then begin
            P:=Q; Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A))); Continue;
          end;
          Q:=P;
          if ReadPenaltySetting(Source,Cmd,Q,PenaltyKind,Penalty) and (Q<=Limit+1) and
             UsesStandardDefinition(Scope.Find(Cmd)) then begin
            P:=Q; Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
            ControlWordSpace(Node); Continue;
          end;
          if ReadBreakPenalty(Source,Cmd,Q,Penalty,PenaltyMode) and (Q<=Limit+1) and
             UsesStandardDefinition(Scope.Find(Cmd)) then begin
            P:=Q; Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
            ControlWordSpace(Node); Continue;
          end;
          if Cmd='twocolumn' then begin
            Q:=P; SkipTeXSpace(Source,Q);
            if (Q<=Limit) and (Source[Q]='[') and UsesStandardDefinition(Scope.Find(Cmd)) then begin
              Node:=Result.Add(TMathNode.Create(mkGroup)); OptionalText(Node,A,cmInternalVertical); Continue;
            end;
          end;
          if ((Cmd='par') or (Cmd='newpage') or (Cmd='clearpage') or
             (Cmd='onecolumn') or (Cmd='twocolumn') or (Cmd='nointerlineskip') or
             (Cmd='@') or (Cmd='/') or (Cmd='-') or (Cmd='nocorr')) and
            UsesStandardDefinition(Scope.Find(Cmd)) then begin
            Node:=Result.Add(TMathNode.Create(mkTextCommand,Copy(Source,A,P-A)));
            ControlWordSpace(Node); Continue;
          end;
          if ((Cmd='\') or (Cmd='newline')) and ReadTextLineBreak(Source,Cmd,Q,Space,KeepNext,RegistryLengths(Scope)) and
             (Q<=Limit+1) and UsesStandardDefinition(Scope.Find(Cmd)) then begin
            P:=Q; Node:=Result.Add(TMathNode.Create(mkTextCommand,Copy(Source,A,P-A)));
            ControlWordSpace(Node); Continue;
          end;
          if ReadVerticalSkip(Source,Cmd,Q,Space,Scope.Engine,RegistryLengths(Scope)) and (Q<=Limit+1) and
             UsesStandardDefinition(Scope.Find(Cmd)) then begin
            P:=Q; Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
            ControlWordSpace(Node); Continue;
          end;
          if (Cmd='hskip') or (Cmd='kern') then begin
            Q:=P; Info:=Scope.Find(Cmd);
            if UsesStandardDefinition(Info) and
               ReadSpacePrimitive(Source,Cmd,Q,Space,Scope.Engine,RegistryLengths(Scope)) and (Q<=Limit+1) then begin
              Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,Q-A)));
              P:=Q; while (P<=Limit) and (Source[P] in [' ',#9,#10,#13]) do Inc(P);
              Node.Suffix:=Copy(Source,Q,P-Q); Continue;
            end;
          end;
          if (Cmd<>' ') and (Cmd<>'space') and ReadHorizontalSpace('\'+Cmd,Space) then begin
            Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
            ControlWordSpace(Node); Continue;
          end;
          if (Cmd='protect') or (Cmd='relax') then begin
            while (P<=Limit) and (Source[P] in [' ',#9,#10,#13]) do Inc(P);
            Node:=Result.Add(TMathNode.Create(mkRaw,Copy(Source,A,P-A))); Node.Hidden:=True; Continue;
          end;
          if SectionControl(Cmd) then begin
            Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A))); Node.SectionChange:=True;
            Scope.ApplySectionControl(Cmd,Scopes); Continue;
          end;
          if SectionIndex(Cmd)>=0 then begin
            Q:=SectionTitleAt(Source,P,Starred);
            if (Q>0) and (Q<=Limit) then begin
              P:=Q+1; Node:=Result.Add(TMathNode.Create(mkGroup)); Node.Prefix:=Copy(Source,A,P-A);
              Node.SectionChange:=True; Scope.AdvanceSection(Cmd,Starred,Scopes);
              Node.Add(Part(P,Limit,True));
              if (P<=Limit) and (Source[P]='}') then begin Node.Suffix:='}'; Inc(P); end;
              Continue;
            end;
          end;
          if (Cmd='hrule') or (Cmd='vrule') then begin
            Q:=P;
            while ReadTeXRuleDimension(Source,Q,Env,Error) do P:=Q;
            Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
            ControlWordSpace(Node,True); Continue;
          end;
          if (Cmd='xymatrix') or (Copy(Cmd,1,9)='xymatrix@') then begin
            Q:=P;
            while (Q<=Limit) and not (Source[Q] in ['{',#10,#13]) do Inc(Q);
            if Copy(Source,Q,1)='{' then begin ReadGroup(Q,'{','}'); P:=Q; end;
            Result.Add(SourceCommand(Copy(Source,A,P-A))); Continue;
          end;
          if IsTeXInputCommand(Cmd) then begin
            ReadTeXInput(Source,Cmd,P);
            Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A))); Continue;
          end;
          if IsGeneratedTeXCommand(Cmd) then begin
            if Copy(Source,P,1)='*' then Inc(P);
            Q:=P; SkipTeXSpace(Source,Q);
            if Copy(Source,Q,1)='[' then begin ReadGroup(Q,'[',']'); P:=Q; SkipTeXSpace(Source,Q); end;
            if Copy(Source,Q,1)='{' then begin ReadGroup(Q,'{','}'); P:=Q; end;
            Node:=TMathNode.Create(mkCommand,Copy(Source,A,P-A)); Result.Add(Node); Continue;
          end;
          Info:=Scope.Find(Cmd);
          if ((Cmd='hspace') or IsResizeBox(Cmd)) and (Copy(Source,P,1)='*') then begin Inc(P); Cmd:=Cmd+'*'; Info:=Scope.Find(Cmd); end;
          if ((Cmd='hologo') or (Cmd='Hologo')) and UsesStandardDefinition(Info) then begin
            Q:=P; ReadGroup(Q,'{','}'); Token:=Copy(Source,A,Q-A);
            if TeXLogoName(Token)<>'' then begin
              Result.Add(TMathNode.Create(mkTextCommand,Token)); P:=Q; Continue;
            end;
          end;
          if IsTextStyleSwitch(Cmd) and ((Info=nil) or (Info.PackageSource<>'')) then begin
            ReadTextStyleArguments(Source,Cmd,P);
            Node:=Result.Add(SourceCommand(Copy(Source,A,P-A))); ControlWordSpace(Node); Continue;
          end;
          if ((Info=nil) or not Info.Undefined) and ((TeXTextAccent(Cmd)>=0) or
            ((Info<>nil) and ((Info.GlyphFont<>'') or (Info.GlyphPlan<>''))) or ((Info<>nil) and Info.Expandable and
            ((Info.PackageSource='') or (not KnownTextCommand(Cmd) and not IsTextFormat(Cmd))))) then begin
            Node:=Result.Add(TMathNode.Create(mkCommand,Copy(Source,A,P-A)));
            Node.ListMode:=Mode; StartPreviewCommand(Node,Info,Source,P,Limit);
            if Info<>nil then Node.LiteralArguments:=Scope.RequiresLiteralArguments(Cmd);
            Count:=1; if Info<>nil then Count:=Info.ArgCount;
            if Info<>nil then Count:=PackageArgumentCount(Info.PreviewAdapter,Source,P,Count);
            if TeXTextAccent(Cmd)>=0 then Count:=1;
            ReadArguments(Count);
            FinishPreviewCommand(Node,Info,Scope,Source,P,Limit);
            if Node.Kind=mkCommand then ControlWordSpace(Node);
            Continue;
          end;
          if Cmd='item' then Env:=ItemEnvironment(StopEnv);
          if ((Cmd='item') and (Env<>'')) or ((Cmd='bibitem') and (StopEnv='thebibliography')) then begin
            Node:=Result.Add(TMathNode.Create(mkGroup));
            if Cmd='bibitem' then ReadBibItem(Source,P,Error)
            else begin
              if Scope.Presentation then ReadBeamerOverlay(Source,P);
              Q:=P; SkipTeXSpace(Source,Q);
              if (Q<=Limit) and (Source[Q]='[') and (Env<>'description') then begin
                ReadGroup(Q,'[',']'); P:=Q;
              end;
            end;
            Node.Prefix:=Copy(Source,A,P-A);
            if (Cmd='item') and (Env='description') and (Q<=Limit) and (Source[Q]='[') then
              OptionalText(Node.Add(TMathNode.Create(mkOptional)),P);
            Node.Add(Part(P,Limit,False,Vertical,StopEnv,Cmd)); Continue;
          end;
          if Cmd='begin' then
          begin
            Q:=P; Env:=ReadGroup(Q,'{','}');
            if (Env='verbatim') or (Env='verbatim*') or (Env='lstlisting') or
              ((Env<>'filecontents') and (Env<>'filecontents*') and IsTeXVerbatimEnvironment(Env)) then begin
              EndAt:=Min(Limit+1,EnvironmentEnd(Source,A,Env));
              if Env='lstlisting' then ReadTeXGroup(Source,Q,'[',']',False,nil,EndAt-1);
              Node:=TMathNode.Create(mkVerbatim,Env); Node.Prefix:=Copy(Source,A,Q-A);
              Node.Add(TMathNode.Create(mkProse,Copy(Source,Q,EndAt-Q))); P:=EndAt;
              if P<=Limit then begin ReadTeXCommand(Source,P); ReadGroup(P,'{','}'); end;
              P:=Min(P,Limit+1); Node.Suffix:=Copy(Source,EndAt,P-EndAt); Result.Add(Node); Continue;
            end;
            if TableEnvironment(Env) then begin
              EndAt:=EnvironmentEnd(Source,A,Env);
              Table:=TTeXTable.Create;
              try
                if Table.Load(Copy(Source,A,Min(Limit+1,EndAt+Length(Env)+6)-A)) then begin
                  if (Result.Children.Count=0) or (TMathNode(Result.Children.Last).Kind<>mkProse) then
                    Result.Add(TMathNode.Create(mkProse));
                  Node:=Result.Add(TParsedTable.Create(mkTable,Env)); Node.Prefix:=Table.Prefix;
                  for J:=0 to Table.Rows.Count-1 do begin
                    TableRow:=TTableRow(Table.Rows[J]); RowNode:=Node.Add(TMathNode.Create(mkTableRow)); RowNode.Prefix:=TableRow.Leading;
                    RowNode.Hidden:=not Table.VisibleSection(TableRow.Section);
                    for K:=0 to TableRow.Cells.Count-1 do begin
                      if TableRow.Cells[K]=CoveredTableCell then begin
                        CellNode:=RowNode.Add(TMathNode.Create(mkTableCell)); CellNode.Hidden:=True; Continue;
                      end;
                      P:=A+TableRow.Starts[K]; CellEnd:=P+Length(TableRow.Cells[K]);
                      CellNode:=RowNode.Add(TMathNode.Create(mkTableCell));
                      if (Pos('$',Table.ColumnBefore(K,J))>0) and (Pos('$',Table.ColumnAfter(K,J))>0) then begin
                        Option:=CellNode.Add(TMathNode.Create(mkFormula));
                        if not ParseMath(Copy(Source,P,CellEnd-P),MathRoot,Error,Scope,True,@ParagraphModel.ParseParagraph,Scopes) then
                          MathRoot:=TMathNode.Create(mkText,Copy(Source,P,CellEnd-P));
                        Option.Add(MathRoot); P:=CellEnd;
                      end else CellNode.Add(Part(P,CellEnd-1,False,cmRestrictedText));
                      if K+Table.CellSpan(J,K).Columns<TableRow.Cells.Count then CellNode.Suffix:='&';
                      FirstAt:=J; LastAt:=K; CellNode.Hidden:=Table.CellOwner(FirstAt,LastAt);
                    end;
                    RowNode.Suffix:=TableRow.Ending;
                  end;
                  Node.Suffix:=Table.Suffix; P:=A+MathSourceLength(Node);
                  Continue;
                end;
              finally Table.Free; end;
            end;
            Definition:=Scope.FindEnvironment(Env);
            if Definition<>nil then begin
              P:=Q; Node:=Result.Add(TMathNode.Create(mkEnvironment,Env)); Node.Prefix:=Copy(Source,A,P-A);
              Info:=Definition; ReadArguments(Definition.HeaderCount); ReadBody;
              RefreshArgumentDefaults(Node,Definition); Continue;
            end;
            if (Env<>'') and not RenderedEnvironment(Env) then begin
              EndAt:=EnvironmentEnd(Source,A,Env); P:=EndAt;
              if P<=Limit then begin ReadTeXCommand(Source,P); ReadGroup(P,'{','}'); end;
              P:=Min(P,Limit+1); Result.Add(SourceCommand(Copy(Source,A,P-A))); Continue;
            end;
            if Env<>'' then
            begin
              P:=Q; Node:=Result.Add(TMathNode.Create(mkEnvironment,Env)); Node.Prefix:=Copy(Source,A,P-A);
              if Env='thebibliography' then begin
                ReadGroup(P,'{','}'); Node.Prefix:=Copy(Source,A,P-A);
                ReadBody; Continue;
              end;
              if Env='adjustbox' then begin
                Option:=Node.Add(TMathNode.Create(mkGroup)); Option.Hidden:=True;
                ReadTextGroup(Option,False);
              end;
              if Scope.Presentation and BeamerEnvironment(Env) then begin
                ReadBeamerOverlay(Source,P);
                Q:=P; SkipTeXSpace(Source,Q); if Copy(Source,Q,1)='[' then begin ReadGroup(Q,'[',']'); P:=Q; end;
                if (Env='column') or (Env='overlayarea') then begin
                  Q:=P; SkipTeXSpace(Source,Q); if Copy(Source,Q,1)='{' then begin ReadGroup(Q,'{','}'); P:=Q; end;
                  if Env='overlayarea' then ReadGroup(P,'{','}');
                end;
                Node.Prefix:=Copy(Source,A,P-A);
                if (Env='block') or (Env='alertblock') or (Env='exampleblock') then BeamerArgument(Node,'@beamer:blocktitle');
                ReadBody;
              Continue;
              end;
              if Scope.Presentation and Scope.IsTheorem(Env) then begin
                ReadBeamerOverlay(Source,P); Node.Prefix:=Copy(Source,A,P-A); Q:=P;
              end;
              if (Env='multicols') or (Env='multicols*') then begin
                ReadGroup(P,'{','}'); Node.Prefix:=Copy(Source,A,P-A);
                for I:=1 to 2 do begin
                  Q:=P; SkipTeXSpace(Source,Q); if (Q>Limit) or (Source[Q]<>'[') then Break;
                  Option:=Node.Add(TMathNode.Create(mkOptional)); Option.Hidden:=I=2;
                  OptionalText(Option,P,cmInternalVertical);
                end;
                ReadBody; Continue;
              end;
              if Env='minipage' then begin
                for I:=1 to 3 do begin
                  Q:=P; SkipTeXSpace(Source,Q); if Copy(Source,Q,1)<>'[' then Break;
                  P:=Q; ReadGroup(P,'[',']');
                end;
                ReadGroup(P,'{','}'); Node.Prefix:=Copy(Source,A,P-A); Q:=P;
              end;
              if (Env='wrapfigure') or (Env='wraptable') then begin
                SkipTeXSpace(Source,P); if Copy(Source,P,1)='[' then ReadGroup(P,'[',']');
                ReadGroup(P,'{','}');
                SkipTeXSpace(Source,P); if Copy(Source,P,1)='[' then ReadGroup(P,'[',']');
                ReadGroup(P,'{','}'); Node.Prefix:=Copy(Source,A,P-A); Q:=P;
              end;
              SkipTeXSpace(Source,Q);
              if (Env='tcolorbox') and (Q<=Limit) and (Source[Q]='[') then begin
                Option:=Node.Add(TMathNode.Create(mkOptional)); Option.Prefix:=Copy(Source,P,Q-P)+'[';
                After:=Q; Error:=ReadGroup(After,'[',']'); EndAt:=After-1;
                if Copy(Source,EndAt,1)=']' then Option.Suffix:=']' else Inc(EndAt);
                TitleNode:=nil;
                for Entry in DiagramOptions(Error,Q) do if (Entry.Name='title') and Entry.HasValue then begin
                  FirstAt:=Entry.ValueRange.First+1; LastAt:=Entry.ValueRange.Last;
                  if Copy(Source,FirstAt,1)='{' then begin Inc(FirstAt); if Copy(Source,LastAt,1)='}' then Dec(LastAt); end;
                  TitleNode:=Option.Add(TMathNode.Create(mkGroup,'@boxtitle')); TitleNode.Prefix:=Copy(Source,Q+1,FirstAt-Q-1);
                  TitleNode.Suffix:=Copy(Source,LastAt+1,EndAt-LastAt-1);
                  P:=FirstAt; TitleNode.Add(Part(P,LastAt,False)); Break;
                end;
                if TitleNode=nil then begin Option.Prefix:=Copy(Source,P,EndAt-P); Option.Hidden:=True; end;
                P:=After;
              end else if (Q<=Limit) and (Source[Q]='[') and
                (Env<>'quote') and (Env<>'quotation') and (Env<>'verse') then begin
                Option:=Node.Add(TMathNode.Create(mkOptional));
                Option.LiteralArguments:=(Env<>'proof') and not Scope.IsTheorem(Env);
                OptionalText(Option,P);
              end else if (Env='proof') or Scope.IsTheorem(Env) then begin
                Option:=TMathNode.Create(mkOptional); Option.Add(TMathNode.Create(mkProse)); Node.Add(Option);
              end;
              ReadBody; Continue;
            end;
          end;
          Structural:=(Cmd='begin') or (Cmd='end') or (Cmd='item') or
            IsCommandDeclaration(Cmd) or (Cmd='label') or
            IsTeXInputCommand(Cmd) or (Cmd='usepackage');
          Editable:=IsTextFormat(Cmd) or (Cmd='textcolor') or (Cmd='title') or (Cmd='caption') or (Cmd='captionof') or
            (Cmd='footnote') or (Cmd='footnotetext') or (Cmd='marginpar');
          Node:=ReferenceNode(Source,Cmd,A,P,Limit,mkProse);
          if Node<>nil then begin Result.Add(Node); Continue; end;
          if (P<=Limit) and (Source[P]='*') then Inc(P);
          if Cmd='captionof' then ReadGroup(P,'{','}');
          if (Cmd='multicolumn') or (Cmd='multirow') then begin
            Q:=P;
            if Cmd='multirow' then ReadGroup(Q,'[',']');
            ReadGroup(Q,'{','}');
            if Cmd='multirow' then ReadGroup(Q,'[',']');
            ReadGroup(Q,'{','}');
            if Cmd='multirow' then ReadGroup(Q,'[',']');
            SkipTeXSpace(Source,Q);
            if Copy(Source,Q,1)='{' then begin
              P:=Q+1; Node:=Result.Add(TMathNode.Create(mkGroup)); Node.Prefix:=Copy(Source,A,P-A);
              Node.Add(Part(P,Limit,True)); if (P<=Limit) and (Source[P]='}') then begin Node.Suffix:='}'; Inc(P); end;
              Continue;
            end;
          end;
          if (Cmd='def') or (Cmd='gdef') or (Cmd='edef') or (Cmd='xdef') then
          begin
            while (P<=Limit) and (Source[P]<>'{') do Inc(P);
            ReadGroup(P,'{','}');
          end
          else
          begin
            Q:=P; SkipTeXSpace(Source,Q);
            while (Q<=Limit) and (Source[Q]='[') do
            begin ReadGroup(Q,'[',']'); P:=Q; SkipTeXSpace(Source,Q); end;
            Q:=P; SkipTeXSpace(Source,Q);
            if (Cmd='textcolor') and (Q<=Limit) and (Source[Q]='{') then begin ReadGroup(Q,'{','}'); SkipTeXSpace(Source,Q); end;
            if Editable and (Q<=Limit) and (Source[Q]='{') then
            begin
              P:=Q+1; Node:=Result.Add(TMathNode.Create(mkGroup)); Node.Prefix:=Copy(Source,A,P-A);
              Node.Add(Part(P,Limit,True,ArgumentMode));
              if (P<=Limit) and (Source[P]='}') then begin Node.Suffix:='}'; Inc(P); end;
              Continue;
            end;
            while (Q<=Limit) and (Source[Q]='{') do
            begin
              Env:=ReadGroup(Q,'{','}'); P:=Q;
              SkipTeXSpace(Source,Q);
              if (Q<=Limit) and (Source[Q]='[') then
              begin ReadGroup(Q,'[',']'); P:=Q; SkipTeXSpace(Source,Q); end;
            end;
          end;
          if Structural and not (IsTeXInputCommand(Cmd) or (Cmd='usepackage')) then
            Result.Add(TMathNode.Create(mkRaw,Copy(Source,A,P-A)))
          else if KnownTextCommand(Cmd) and ((Info=nil) or (Info.PackageSource<>'') or not Info.Undefined) then begin
            Node:=Result.Add(TMathNode.Create(mkTextCommand,Copy(Source,A,P-A))); ControlWordSpace(Node);
          end
          else begin
            Result.Add(SourceCommand(Copy(Source,A,P-A)));
          end;
          Continue;
        end;
        if Source[P]='{' then
        begin
          Inc(P); Node:=Result.Add(TMathNode.Create(mkGroup)); Node.Prefix:='{';
          Node.Add(Part(P,Limit,True,Mode));
          if (P<=Limit) and (Source[P]='}') then begin Node.Suffix:='}'; Inc(P); end;
          Continue;
        end;
        if Source[P] in [' ',#9,#10,#13] then
        begin
          while (P<=Limit) and (Source[P] in [' ',#9,#10,#13]) do Inc(P);
          Result.Add(TMathNode.Create(mkProse,Copy(Source,A,P-A))); Continue;
        end;
        if Source[P]='~' then begin Inc(P); Result.Add(TMathNode.Create(mkProse,'~')); Continue; end;
        if Source[P] in ['}','$','&'] then
        begin Inc(P); Result.Add(TMathNode.Create(mkRaw,Copy(Source,A,P-A))); Continue; end;
        while (P<=Limit) and not (Source[P] in WordStops) do Inc(P);
        { Keep trailing whitespace in the editable word, but outside its position markers. }
        while (P<=Limit) and (Source[P] in [' ',#9,#10,#13]) do Inc(P);
        Result.Add(TMathNode.Create(mkProse,Copy(Source,A,P-A)));
      end;
      Result.ListMode:=Mode;
      if (Result.Children.Count=0) or (TMathNode(Result.Children.Last).Kind<>mkProse) then
        Result.Add(TMathNode.Create(mkProse));
    except Result.Free; raise; end;
    finally
      if LocalScope<>nil then begin Scopes.Delete(Scopes.Count-1); Scope:=SavedScope; LocalScope.Free; end;
      Dec(Nesting);
    end;
  end;
var P:Integer;
begin
  ShortVerbs:=[]; if Macros<>nil then ShortVerbs:=Macros.ShortVerbs;
  WordStops:=ShortVerbs+[' ',#9,#10,#13,'\','{','}','$','%','&','~'];
  Visible:=MaskShortVerbs(Source,ShortVerbs);
  HasDefinitions:=ContainsTeXDefinitions(Visible,Macros,True); OwnScope:=(Macros=nil) or HasDefinitions;
  NextChild:=0;
  if OwnScope then Previous:=nil;
  if Previous<>nil then SourceDifference(OldSource,Source,ChangeStart,OldEnd,ChangeEnd);
  if not OwnScope then Scope:=Macros
  else if Macros<>nil then Scope:=Macros.Clone else begin Scope:=TMacroRegistry.Create; Scope.Load('',GetCurrentDir); end;
  Scopes:=TList.Create; Scopes.Add(Scope);
  try
    if InitialMode=cmUnspecified then
      if MathTextActive then InitialMode:=cmRestrictedText else InitialMode:=cmVertical;
    Nesting:=0; FrameDepth:=0; NextSpan:=0; Spans:=FindMath(Visible); P:=1;
    Result:=Part(P,Length(Source),False,InitialMode);
    try
      PrepareDefinitionBodies(Result,Scope); PrepareCommutativeDiagrams(Result,Scope,@ParagraphModel.ParseParagraph); Serial:=0; Number(Result);
    except Result.Free; raise; end;
  finally Scopes.Free; if OwnScope then Scope.Free; end;
end;

function InstrumentParagraph(Node:TMathNode):string;
var I,P:Integer; WordText,Command:string;
begin
  if Node.NativePackage or Node.LiteralArguments then Exit(Node.TeX);
  if Node.Kind in [mkDefinition,mkUnknownCommand,mkComment,mkVerbatim,mkDiagram] then Exit(Node.TeX);
  if IsLabelField(Node) then Exit(Node.TeX);
  if IsVerbatimField(Node) then Exit(Node.TeX);
  if Node.Kind=mkTextCommand then begin
    P:=1; Command:=ReadTeXCommand(Node.Text,P);
    { Structural controls must see their following tokens directly, and must
      not gain leavevmode/save-position nodes on either side of a forced break. }
    if (Command='\') or (Command='newline') or (Command='par') or
      (Command='linebreak') or (Command='nolinebreak') or (Command='pagebreak') or
      (Command='nopagebreak') or (Command='columnbreak') or (Command='newcolumn') or (Command='newpage') or (Command='clearpage') or
      (Command='onecolumn') or (Command='twocolumn') or
      (Command='nointerlineskip') then Exit(Node.TeX);
  end;
  { A save-position whatsit on its own between displays can start an empty
    TeX paragraph. Whitespace has no printed field; retain it literally. }
  if (Node.Kind=mkProse) and (Trim(Node.Text)='') then Exit(Node.Text);
  if (Node.Kind=mkOptional) and (Node.TeX='') then Exit('');
  if Node.Kind=mkFormula then begin
    WordText:=InstrumentMath(TMathNode(Node.Children[0]));
    if (Node.Suffix='') and (Copy(Node.Prefix,1,11)='\ensuremath') then
      WordText:='{'+WordText+'}';
    Exit(Node.Prefix+WordText+Node.Suffix);
  end;
  if Node.Kind in [mkProse,mkTextCommand] then
  begin
    WordText:=TrimRight(Node.Text);
    if WordText='' then
      Exit('\PasTeXTextPosition{'+IntToStr(Node.ID)+'}{S}'+Node.Text+
        '\PasTeXTextPosition{'+IntToStr(Node.ID)+'}{E}');
    Exit('\PasTeXTextField{'+IntToStr(Node.ID)+'}{'+WordText+Node.Suffix+'}'+
      Copy(Node.Text,Length(TrimRight(Node.Text))+1,MaxInt));
  end;
  Result:=Node.Prefix;
  if Node.Kind in [mkRaw,mkText,mkCommand] then Result:=Result+Node.Text;
  for I:=0 to Node.Children.Count-1 do Result:=Result+InstrumentParagraph(TMathNode(Node.Children[I]));
  Result:=Result+Node.Suffix;
end;
end.
