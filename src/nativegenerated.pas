unit NativeGenerated;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXContext, TeXStyles;
type
  TGeneratedRow=record
    Text,LabelText,Page:string;
    Indent:Double;
    Offset:Integer;
    Bold,Title,Leaders:Boolean;
  end;
  TGeneratedRows=array of TGeneratedRow;
function NativeGeneratedRows(const Command,Source:string; Context:TTeXContext; Styles:TTeXStyles=nil):TGeneratedRows;
implementation
uses Classes, SysUtils, Math, TeXMacros, TeXSectioning, TeXDocument, BibliographyData, TeXBibliography;
function NativeGeneratedRows(const Command,Source:string; Context:TTeXContext; Styles:TTeXStyles):TGeneratedRows;
var P,Q,Depth,TocDepth,Level,Count:Integer; Cmd,Name,Title,Text,Options,Extension:string;
    Chapters,NoHeading:Boolean; Entry:TContentsEntry; Item:TBibliographyItem;
    List:TBibDirective; Entries:TBibliographyItems;
  procedure Add(const Text,LabelText,Page:string; Offset:Integer; Indent:Double; Bold,Title,Leaders:Boolean);
  var I:Integer;
  begin
    I:=Count; Inc(Count); if I=Length(Result) then SetLength(Result,2*I+16);
    Result[I].Text:=Text; Result[I].LabelText:=LabelText;
    Result[I].Page:=Page; Result[I].Offset:=Offset; Result[I].Indent:=Indent;
    Result[I].Bold:=Bold; Result[I].Title:=Title; Result[I].Leaders:=Leaders;
  end;
begin
  Result:=nil; if Context=nil then Exit;
  Count:=0;
  if Styles=nil then Styles:=Context.Styles;
  Chapters:=Styles.HasChapters;
  if Chapters then Name:='chapter' else Name:='section';
  if IsContentsTeXCommand(Command) then begin
    case Command of
      'tableofcontents':begin Extension:='toc'; Title:=Styles.Name('contentsname','Contents'); end;
      'listoffigures':begin Extension:='lof'; Title:=Styles.Name('listfigurename','List of Figures'); end;
      else begin Extension:='lot'; Title:=Styles.Name('listtablename','List of Tables'); end;
    end;
    TocDepth:=TeXCounterSetting(Context.StylePreamble,'tocdepth',3-Ord(Chapters));
    Add('\'+Name+'*{'+Title+'}','','',-1,0,False,True,False);
    { Use the same active commands and counters as labels and captions. }
    for Entry in Context.Contents do begin
      if Entry.Extension<>Extension then Continue;
      if Extension='toc' then begin
        Level:=SectionIndex(Entry.Kind);
        if not Entry.Manual and (Level-1>TocDepth) then Continue;
        Depth:=Max(0,Level-2+Ord(Chapters));
      end else Depth:=1;
      if Entry.Manual then Q:=15*Depth
      else case Depth of 0:Q:=0; 1:Q:=15; 2:Q:=38; 3:Q:=70; else Q:=100; end;
      Add(ReferenceTitle(Entry.Title),Entry.Number,Context.NativePageNumber(Entry.Offset),
        Entry.Offset,Q/10,(Depth=0) and not Entry.Manual,False,Entry.Manual or (Depth>0));
    end;
  end else begin
    P:=1;
    while NextBibDirective(Source,P,List) do begin
      if (List.Name='bibliographystyle') or (Copy(List.Name,1,3)='add') then Continue;
      Title:=''; NoHeading:=False; Options:='';
      if List.Name<>'bibliography' then Options:=List.Value;
      Q:=1;
      while Q<=Length(Options) do if SplitTeXOption(NextTeXListItem(Options,Q),Cmd,Text) then
        case Cmd of
          'title':Title:=Text;
          'heading':NoHeading:=Text='none';
        end;
      Entries:=Context.Bibliography.FormattedItems(Options);
      if (Length(Entries)=0) and (List.Name<>'bibliography') then Continue;
      if Title='' then Title:=Styles.BibliographyTitle;
      if not NoHeading then Add('\'+Name+'*{'+Title+'}','','',-1,0,False,True,False);
      for Item in Entries do
        Add(Item.Text,Item.LabelText,'',Context.Bibliography.CitationOffset(Item.Key),0,False,False,False);
    end;
  end;
  SetLength(Result,Count);
end;
end.
